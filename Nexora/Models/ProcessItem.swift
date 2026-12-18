import Foundation

/// Süreç durumu (`extern_proc.p_stat`).
enum ProcessStatus: String, Sendable, CaseIterable {
    case running
    case sleeping
    case stopped
    case idle
    case zombie
    case unknown

    var title: String {
        switch self {
        case .running: "Çalışıyor"
        case .sleeping: "Uyuyor"
        case .stopped: "Durduruldu"
        case .idle: "Boşta"
        case .zombie: "Zombi"
        case .unknown: "Bilinmiyor"
        }
    }

    /// `p_stat` değerini duruma çevirir.
    static func from(pStat: Int8) -> ProcessStatus {
        switch pStat {
        case 1: .idle      // SIDL
        case 2: .running   // SRUN
        case 3: .sleeping  // SSLEEP
        case 4: .stopped   // SSTOP
        case 5: .zombie    // SZOMB
        default: .unknown
        }
    }
}

/// Uygulama ile yardımcı süreç ayrımı.
enum ProcessKind: String, Sendable, CaseIterable {
    case application
    case process

    var title: String {
        switch self {
        case .application: "Uygulama"
        case .process: "Süreç"
        }
    }
}

/// CPU / bellek değerlerinin kaynağı.
enum ProcessStatsSource: String, Sendable {
    /// Doğrudan `libproc` üzerinden.
    case libproc
    /// Çekirdeğin root olmayan uygulamalara kapattığı süreçler için Apple'ın `top` aracı.
    case systemTool
    case unavailable
}

/// Bir uygulama veya süreç satırı.
struct ProcessItem: Sendable, Identifiable, Hashable {
    var id: Int32 { pid }

    var pid: Int32
    var parentPID: Int32
    var name: String
    var command: String
    var path: String?
    var bundleIdentifier: String?
    var bundlePath: String?
    var uid: UInt32
    /// Çekirdek başına CPU kullanımı (%). 100'ün üzerine çıkabilir.
    var cpuUsage: Double?
    var memoryBytes: UInt64?
    var status: ProcessStatus
    var kind: ProcessKind
    var isSystem: Bool
    var isProtected: Bool
    var protectionReason: String?
    var statsSource: ProcessStatsSource

    // Sıralama anahtarları (isteğe bağlı değerler için güvenli karşılaştırma).
    var cpuSortValue: Double { cpuUsage ?? -1 }
    var memorySortValue: UInt64 { memoryBytes ?? 0 }

    var iconPath: String? { bundlePath }
    var bundleIdentifierDisplay: String { bundleIdentifier ?? "—" }
    var cpuDisplay: String {
        guard let cpuUsage else { return "—" }
        return Format.percentValue(min(cpuUsage, 999), fractionDigits: 1)
    }
    var memoryDisplay: String { memoryBytes.map(Format.memory) ?? "—" }

    var statsSourceTitle: String {
        switch statsSource {
        case .libproc: "libproc"
        case .systemTool: "top (sistem aracı)"
        case .unavailable: "Okunamadı"
        }
    }
}

/// Bir süreç sonlandırma denemesinin sonucu.
enum TerminationOutcome: Sendable, Equatable {
    case terminated
    case stillRunning
    case skipped(reason: String)
    case failed(message: String)
}

struct TerminationResult: Sendable, Identifiable, Equatable {
    var id: Int32 { pid }
    var pid: Int32
    var name: String
    var outcome: TerminationOutcome
    var usedPrivileges: Bool

    var isSuccess: Bool {
        if case .terminated = outcome { return true }
        return false
    }

    var message: String {
        switch outcome {
        case .terminated:
            usedPrivileges ? "Yönetici yetkisiyle sonlandırıldı." : "Sonlandırıldı."
        case .stillRunning:
            "Hâlâ çalışıyor. Kalıcı olarak kapatmak için Force Quit kullanın."
        case let .skipped(reason):
            reason
        case let .failed(message):
            message
        }
    }
}
