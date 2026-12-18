import Foundation

/// System Cleaner kategorileri.
enum CleanerCategory: String, Sendable, CaseIterable, Identifiable {
    case userCache
    case appCache
    case userLogs
    case tempFiles
    case appLeftovers

    var id: String { rawValue }

    var title: String {
        switch self {
        case .userCache: "Kullanıcı Önbelleği"
        case .appCache: "Uygulama Önbelleği"
        case .userLogs: "Kullanıcı Günlükleri"
        case .tempFiles: "Eski Geçici Dosyalar"
        case .appLeftovers: "Uygulama Kalıntıları"
        }
    }

    var description: String {
        switch self {
        case .userCache:
            "~/Library/Caches altındaki önbellek klasörleri."
        case .appCache:
            "Uygulama kapsayıcılarındaki önbellek klasörleri."
        case .userLogs:
            "~/Library/Logs altındaki günlük ve çökme raporları."
        case .tempFiles:
            "Yedi günden eski, geçici klasördeki dosyalar."
        case .appLeftovers:
            "Artık kurulu olmayan uygulamalara ait kalıntılar."
        }
    }

    var systemImage: String {
        switch self {
        case .userCache: "internaldrive"
        case .appCache: "shippingbox"
        case .userLogs: "doc.text"
        case .tempFiles: "clock.arrow.circlepath"
        case .appLeftovers: "trash"
        }
    }
}

/// Temizlenebilir tek bir öğe (klasör veya dosya).
struct CleanableItem: Sendable, Identifiable, Hashable {
    var id: String { url.path }

    var url: URL
    var name: String
    var size: UInt64
    var fileCount: Int
    var lastModified: Date?
    var category: CleanerCategory
    var isDirectory: Bool
    /// Şu anda çalışan bir uygulama tarafından kullanılıyor (veya açık dosya içeriyor).
    var isInUse: Bool
    /// macOS bileşenine ait; varsayılan olarak seçilmez.
    var isSystemRelated: Bool
    var note: String?

    var typeDisplay: String { isDirectory ? "Klasör" : "Dosya" }
    var isSelectable: Bool { !isInUse }
}

/// Bir kategorinin tarama sonucu.
struct CategoryScanResult: Sendable {
    var category: CleanerCategory
    var items: [CleanableItem]
    var skippedCount: Int
    var issues: [String]
    var duration: TimeInterval

    var totalSize: UInt64 { items.reduce(0) { $0 &+ $1.size } }
}

enum CleanOutcome: Sendable, Equatable {
    case trashed
    case failed(String)
    case skipped(String)

    var isSuccess: Bool {
        if case .trashed = self { return true }
        return false
    }

    var message: String {
        switch self {
        case .trashed: "Çöp'e taşındı"
        case let .failed(message): message
        case let .skipped(reason): reason
        }
    }
}

struct CleanResult: Sendable, Identifiable {
    var id: String { item.id }
    var item: CleanableItem
    var outcome: CleanOutcome
}
