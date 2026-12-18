import Darwin
import Foundation

/// Kullanıcıya ait süreçlerin açık dosyalarını libproc üzerinden okur.
///
/// Bir dosya herhangi bir süreç tarafından açıksa, o dosya ve onu içeren
/// tüm klasörler "kullanımda" kabul edilir; System Cleaner bu öğelere dokunmaz.
actor OpenFileRegistry {
    private let currentUID = getuid()

    /// Açık dosyaların kendileri ve tüm üst klasörleri.
    func inUsePaths() -> Set<String> {
        var result = Set<String>()
        var buffer = [proc_fdinfo](repeating: proc_fdinfo(), count: 4096)

        for raw in SystemProcessList.all() where raw.pid > 0 && raw.uid == currentUID {
            guard let descriptors = listFileDescriptors(pid: raw.pid, buffer: &buffer) else { continue }
            for descriptor in descriptors where descriptor.proc_fdtype == PROX_FDTYPE_VNODE {
                var info = vnode_fdinfowithpath()
                let size = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
                guard proc_pidfdinfo(raw.pid, descriptor.proc_fd, PROC_PIDFDVNODEPATHINFO, &info, size) == size else {
                    continue
                }
                var pathTuple = info.pvip.vip_path
                let path = CStringBuffer.string(fromTuple: &pathTuple, capacity: Int(MAXPATHLEN))
                guard path.hasPrefix("/") else { continue }
                Self.add(path: Self.normalize(path), to: &result)
            }
        }
        return result
    }

    /// Yolun kendisini ve tüm üst klasörlerini kümeye ekler.
    static func add(path: String, to set: inout Set<String>) {
        var current = path
        while true {
            set.insert(current)
            if current == "/" { break }
            let parent = (current as NSString).deletingLastPathComponent
            if parent.isEmpty || parent == current { break }
            current = parent
        }
    }

    /// /var -> /private/var gibi sembolik bağlantı farklarını giderir.
    static func normalize(_ path: String) -> String {
        if path.hasPrefix("/var/") { return "/private" + path }
        if path.hasPrefix("/tmp/") { return "/private" + path }
        return path
    }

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
            buffer = [proc_fdinfo](repeating: proc_fdinfo(), count: buffer.count * 2)
        }
    }
}
