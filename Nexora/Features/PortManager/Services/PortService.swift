import Darwin
import Foundation

/// Port listesinin tek bir andaki görüntüsü.
struct PortSnapshot: Sendable {
    var entries: [PortEntry]
    /// Dosya tanımlayıcıları okunamayan süreç sayısı (başka kullanıcılara ait süreçler).
    var inaccessibleProcessCount: Int
    /// Süreç listesi çekirdekten alınamadıysa true.
    var listFailed: Bool
    var takenAt: Date
}

protocol PortProviding: Sendable {
    func snapshot(runningApps: [Int32: RunningAppInfo]) async -> PortSnapshot
}

/// libproc üzerinden (PROC_PIDLISTFDS + PROC_PIDFDSOCKETINFO) açık soketleri listeler.
///
/// Not: macOS, root olmayan bir uygulamanın başka kullanıcılara ait süreçlerin
/// dosya tanımlayıcılarını okumasına izin vermez. Bu nedenle root'a ait sistem
/// servislerinin portları listelenemez; uygulama root yetkisi istemez.
actor PortService: PortProviding {
    private let selfPID = getpid()

    func snapshot(runningApps: [Int32: RunningAppInfo]) async -> PortSnapshot {
        let processes = SystemProcessList.all()
        guard !processes.isEmpty else {
            Log.ports.error("Süreç listesi okunamadı")
            return PortSnapshot(entries: [], inaccessibleProcessCount: 0, listFailed: true, takenAt: Date())
        }
        var buffer = [proc_fdinfo](repeating: proc_fdinfo(), count: 4096)
        var entries: [PortEntry] = []
        var inaccessible = 0

        for raw in processes where raw.pid > 0 {
            guard let descriptors = listFileDescriptors(pid: raw.pid, buffer: &buffer) else {
                inaccessible += 1
                continue
            }
            let socketDescriptors = descriptors.filter { $0.proc_fdtype == PROX_FDTYPE_SOCKET }
            guard !socketDescriptors.isEmpty else { continue }

            let path = SystemProcessList.path(of: raw.pid)
            let runningApp = runningApps[raw.pid]
            let classification = ProcessClassifier.classify(
                pid: raw.pid,
                path: path,
                uid: raw.uid,
                flags: raw.flags,
                command: raw.command,
                runningApp: runningApp,
                selfPID: selfPID
            )
            let processName = path.map { URL(fileURLWithPath: $0).lastPathComponent } ?? raw.command

            for descriptor in socketDescriptors {
                guard let entry = makeEntry(
                    pid: raw.pid,
                    fd: descriptor.proc_fd,
                    processName: processName,
                    path: path,
                    runningApp: runningApp,
                    classification: classification
                ) else { continue }
                entries.append(entry)
            }
        }

        return PortSnapshot(
            entries: entries.sorted { $0.port < $1.port },
            inaccessibleProcessCount: inaccessible,
            listFailed: false,
            takenAt: Date()
        )
    }

    // MARK: - Yardımcılar

    private func listFileDescriptors(pid: Int32, buffer: inout [proc_fdinfo]) -> [proc_fdinfo]? {
        while true {
            let bytes = buffer.withUnsafeMutableBytes { raw in
                proc_pidinfo(pid, PROC_PIDLISTFDS, 0, raw.baseAddress, Int32(raw.count))
            }
            guard bytes > 0 else { return nil }
            let count = Int(bytes) / MemoryLayout<proc_fdinfo>.size
            if count < buffer.count {
                return Array(buffer.prefix(count))
            }
            // Tampon dolduysa büyütüp yeniden dene.
            buffer = [proc_fdinfo](repeating: proc_fdinfo(), count: buffer.count * 2)
        }
    }

    private func makeEntry(
        pid: Int32,
        fd: Int32,
        processName: String,
        path: String?,
        runningApp: RunningAppInfo?,
        classification: ProcessClassification
    ) -> PortEntry? {
        var info = socket_fdinfo()
        guard proc_pidfdinfo(pid, fd, PROC_PIDFDSOCKETINFO, &info, Int32(MemoryLayout<socket_fdinfo>.size)) > 0 else {
            return nil
        }
        // Yalnızca IPv4 / IPv6 soketleri.
        guard info.psi.soi_kind == Int32(SOCKINFO_IN) else { return nil }
        let family = info.psi.soi_family
        guard family == AF_INET || family == AF_INET6 else { return nil }

        let transport: TransportProtocol
        switch info.psi.soi_protocol {
        case IPPROTO_TCP: transport = .tcp
        case IPPROTO_UDP: transport = .udp
        default: return nil
        }

        let socket = info.psi.soi_proto.pri_in
        let localPort = UInt16(bigEndian: UInt16(truncatingIfNeeded: socket.insi_lport))
        // Yerel portu olmayan (henüz bağlanmamış) soketler bir portu kullanmaz.
        guard localPort > 0 else { return nil }
        let remotePort = UInt16(bigEndian: UInt16(truncatingIfNeeded: socket.insi_fport))
        let localAddress = family == AF_INET
            ? Self.ipv4String(socket.insi_laddr.ina_46.i46a_addr4)
            : Self.ipv6String(socket.insi_laddr.ina_6)
        let remoteAddress = remotePort > 0
            ? (family == AF_INET
                ? Self.ipv4String(socket.insi_faddr.ina_46.i46a_addr4)
                : Self.ipv6String(socket.insi_faddr.ina_6))
            : nil

        let state = transport == .tcp
            ? ConnectionState.tcp(info.psi.soi_state)
            : ConnectionState.udp(info.psi.soi_state)

        return PortEntry(
            fd: fd,
            port: localPort,
            transportProtocol: transport,
            localAddress: localAddress,
            remoteAddress: remoteAddress,
            remotePort: remotePort > 0 ? remotePort : nil,
            processName: processName,
            pid: pid,
            state: state,
            applicationName: runningApp?.name,
            bundleIdentifier: runningApp?.bundleIdentifier,
            processPath: path,
            isSystem: classification.isSystem,
            isProtected: classification.isProtected,
            protectionReason: classification.protectionReason
        )
    }

    static func ipv4String(_ address: in_addr) -> String {
        var address = address
        var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        guard inet_ntop(AF_INET, &address, &buffer, socklen_t(buffer.count)) != nil else { return "?" }
        return buffer.withUnsafeBufferPointer { pointer in
            guard let base = pointer.baseAddress else { return "?" }
            return CStringBuffer.string(from: base, maxLength: buffer.count)
        }
    }

    static func ipv6String(_ address: in6_addr) -> String {
        var address = address
        var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        guard inet_ntop(AF_INET6, &address, &buffer, socklen_t(buffer.count)) != nil else { return "?" }
        return buffer.withUnsafeBufferPointer { pointer in
            guard let base = pointer.baseAddress else { return "?" }
            return CStringBuffer.string(from: base, maxLength: buffer.count)
        }
    }
}
