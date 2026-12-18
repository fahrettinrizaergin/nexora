import Foundation

/// Bir dosya veya klasörün kapladığı alan.
struct FileSize: Sendable, Equatable {
    var bytes: UInt64
    var fileCount: Int
    /// Bazı alt klasörlere erişilemediyse true.
    var isPartial: Bool

    static let zero = FileSize(bytes: 0, fileCount: 0, isPartial: false)
}

enum FileSizeCalculator {
    /// Verilen yolun (dosya veya klasör) ayrılmış disk alanını hesaplar.
    /// Sembolik bağlantılar izlenmez; gizli dosyalar dahil edilir.
    static func size(of url: URL) -> FileSize {
        let fileManager = FileManager.default
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return .zero }

        if !isDirectory.boolValue {
            let values = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey])
            let bytes = values?.totalFileAllocatedSize ?? values?.fileAllocatedSize ?? values?.fileSize ?? 0
            return FileSize(bytes: UInt64(max(0, bytes)), fileCount: 1, isPartial: false)
        }

        // Hızlı yol: getattrlistbulk ile toplu okuma.
        if let fast = FastDirectoryScanner.directorySize(at: url.path) {
            return fast
        }

        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .isSymbolicLinkKey,
            .totalFileAllocatedSizeKey,
            .fileAllocatedSizeKey,
            .fileSizeKey
        ]
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: keys,
            options: [],
            errorHandler: { _, _ in true }
        ) else {
            return FileSize(bytes: 0, fileCount: 0, isPartial: true)
        }

        var total: UInt64 = 0
        var count = 0
        var partial = false
        for case let fileURL as URL in enumerator {
            guard let values = try? fileURL.resourceValues(forKeys: Set(keys)) else {
                partial = true
                continue
            }
            if values.isSymbolicLink == true { continue }
            guard values.isRegularFile == true else { continue }
            let bytes = values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? values.fileSize ?? 0
            total &+= UInt64(max(0, bytes))
            count += 1
        }
        return FileSize(bytes: total, fileCount: count, isPartial: partial)
    }
}
