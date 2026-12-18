import Darwin
import Foundation

/// sysctl(KERN_PROC) ile okunan ham süreç kaydı.
struct RawProcess: Sendable, Hashable {
    var pid: Int32
    var parentPID: Int32
    var uid: UInt32
    /// p_stat (SIDL, SRUN, SSLEEP, SSTOP, SZOMB).
    var status: Int8
    /// p_flag.
    var flags: Int32
    var command: String
}

/// Sistemdeki süreçleri sysctl üzerinden listeler.
enum SystemProcessList {
    private static let zombieStatus: Int8 = 5

    /// Tüm süreçleri döndürür.
    ///
    /// İlk çağrıda gereken boyut tahmin edilir; süreç sayısı bu süre içinde
    /// artabileceği için tampona pay bırakılır ve çekirdeğe her zaman
    /// tamponun gerçek boyutu bildirilir. Böylece tampon taşması oluşmaz.
    static func all() -> [RawProcess] {
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var estimatedSize = 0
        guard sysctl(&name, UInt32(name.count), nil, &estimatedSize, nil, 0) == 0, estimatedSize > 0 else {
            return []
        }

        let stride = MemoryLayout<kinfo_proc>.stride
        var capacity = estimatedSize / stride + estimatedSize / stride / 4 + 64
        while true {
            var buffer = [kinfo_proc](repeating: kinfo_proc(), count: capacity)
            var size = capacity * stride
            let status = buffer.withUnsafeMutableBytes { raw -> Int32 in
                sysctl(&name, UInt32(name.count), raw.baseAddress, &size, nil, 0)
            }
            if status == 0 {
                let count = min(size / stride, capacity)
                return (0..<count).map { index in
                    makeRawProcess(buffer[index])
                }
            }
            // Tampon yetersizse çekirdek ENOMEM döndürür; iki katına çıkıp yeniden dene.
            guard status == ENOMEM, capacity < 500_000 else { return [] }
            capacity *= 2
        }
    }

    /// Tek bir süreci döndürür.
    static func process(pid: Int32) -> RawProcess? {
        var name: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        var size = MemoryLayout<kinfo_proc>.size
        var entry = kinfo_proc()
        let succeeded = withUnsafeMutablePointer(to: &entry) { pointer in
            sysctl(&name, UInt32(name.count), pointer, &size, nil, 0) == 0
        }
        guard succeeded, size > 0, entry.kp_proc.p_pid == pid else { return nil }
        return makeRawProcess(entry)
    }

    /// Süreç çalışmaya devam ediyor mu? (zombi süreçler sonlanmış sayılır)
    static func isAlive(pid: Int32) -> Bool {
        guard let process = process(pid: pid) else { return false }
        return process.status != zombieStatus
    }

    /// Sürecin çalıştırılabilir dosya yolu (proc_pidpath).
    static func path(of pid: Int32) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard length > 0 else { return nil }
        return buffer.withUnsafeBufferPointer { pointer in
            guard let base = pointer.baseAddress else { return nil }
            return CStringBuffer.string(from: base, maxLength: buffer.count)
        }
    }

    private static func makeRawProcess(_ entry: kinfo_proc) -> RawProcess {
        var command = entry.kp_proc.p_comm
        return RawProcess(
            pid: entry.kp_proc.p_pid,
            parentPID: entry.kp_eproc.e_ppid,
            uid: entry.kp_eproc.e_ucred.cr_uid,
            status: entry.kp_proc.p_stat,
            flags: entry.kp_proc.p_flag,
            command: CStringBuffer.string(fromTuple: &command, capacity: Int(MAXCOMLEN) + 1)
        )
    }
}
