import Foundation

/// `/Applications` altında bulunan bir uygulama.
struct InstalledApp: Sendable, Identifiable, Hashable {
    var id: String { bundleURL.path }

    var name: String
    var bundleIdentifier: String
    var version: String
    var bundleURL: URL
    var size: UInt64
    /// Nexora'nın kendisi: kaldırılamaz.
    var isProtected: Bool

    var locationDisplay: String { bundleURL.deletingLastPathComponent().path }
}

/// İlişkili dosyanın türü.
enum RelatedFileKind: String, Sendable, CaseIterable {
    case applicationBundle
    case applicationSupport
    case cache
    case preferences
    case container
    case groupContainer
    case logs
    case savedState
    case launchAgent
    case launchDaemon
    case webKit
    case httpStorage
    case cookies
    case applicationScripts
    case diagnosticReport
    case other

    var title: String {
        switch self {
        case .applicationBundle: "Uygulama paketi"
        case .applicationSupport: "Uygulama verisi"
        case .cache: "Önbellek"
        case .preferences: "Tercihler"
        case .container: "Kapsayıcı (Container)"
        case .groupContainer: "Grup kapsayıcısı"
        case .logs: "Günlük"
        case .savedState: "Kaydedilmiş durum"
        case .launchAgent: "Başlatma ajanı"
        case .launchDaemon: "Başlatma servisi"
        case .webKit: "WebKit verisi"
        case .httpStorage: "HTTP deposu"
        case .cookies: "Çerez"
        case .applicationScripts: "Uygulama betiği"
        case .diagnosticReport: "Çökme raporu"
        case .other: "Diğer"
        }
    }
}

/// Dosya–uygulama ilişkisinin kesinliği.
enum AssociationConfidence: Sendable, Comparable, Hashable {
    /// Yalnızca uygulama adına dayalı veya başka uygulamalarla paylaşılıyor olabilir.
    case possible
    /// Bundle kimliği ile birebir eşleşme.
    case certain

    var title: String {
        switch self {
        case .certain: "Kesin"
        case .possible: "Olası"
        }
    }
}

/// Silme işleminin durumu.
enum DeletionState: Sendable, Hashable {
    case pending
    case trashed
    case deletedPrivileged
    case failed(String)
    case blocked(String)

    var title: String {
        switch self {
        case .pending: "Bekliyor"
        case .trashed: "Çöp'e taşındı"
        case .deletedPrivileged: "Yönetici yetkisiyle silindi"
        case let .failed(message): "Başarısız: \(message)"
        case let .blocked(reason): "Engellendi: \(reason)"
        }
    }

    var isCompleted: Bool {
        switch self {
        case .trashed, .deletedPrivileged: true
        case .pending, .failed, .blocked: false
        }
    }

    var isFailure: Bool {
        switch self {
        case .failed, .blocked: true
        case .pending, .trashed, .deletedPrivileged: false
        }
    }
}

/// Uygulamayla ilişkilendirilen bir dosya veya klasör.
struct RelatedFile: Sendable, Identifiable, Hashable {
    var id: String { url.path }

    var url: URL
    var size: UInt64
    var kind: RelatedFileKind
    var confidence: AssociationConfidence
    var reason: String
    /// Başka uygulamalarla paylaşılıyor olabilir.
    var isShared: Bool
    var isDirectory: Bool
    var deletionState: DeletionState

    init(
        url: URL,
        size: UInt64,
        kind: RelatedFileKind,
        confidence: AssociationConfidence,
        reason: String,
        isShared: Bool,
        isDirectory: Bool,
        deletionState: DeletionState = .pending
    ) {
        self.url = url
        self.size = size
        self.kind = kind
        self.confidence = confidence
        self.reason = reason
        self.isShared = isShared
        self.isDirectory = isDirectory
        self.deletionState = deletionState
    }

    var typeDisplay: String { isDirectory ? "Klasör" : "Dosya" }
}
