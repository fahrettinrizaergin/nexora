import Foundation

/// Tek bir örnekleme anındaki CPU kullanım bilgisi.
struct CPUSnapshot: Sendable, Equatable {
    /// Toplam kullanım oranı (0...1).
    var usage: Double
    /// Kullanıcı süreçlerinin kullanım oranı (0...1).
    var userUsage: Double
    /// Sistem (kernel) süreçlerinin kullanım oranı (0...1).
    var systemUsage: Double
    /// Boşta kalma oranı (0...1).
    var idleUsage: Double
    var logicalCores: Int
    var physicalCores: Int
    var modelName: String

    static let empty = CPUSnapshot(
        usage: 0, userUsage: 0, systemUsage: 0, idleUsage: 1,
        logicalCores: 0, physicalCores: 0, modelName: "—"
    )
}

/// macOS bellek baskısı seviyesi (`kern.memorystatus_vm_pressure_level`).
enum MemoryPressure: Int, Sendable, Comparable, CaseIterable {
    case normal = 1
    case warning = 2
    case critical = 4

    static func < (lhs: MemoryPressure, rhs: MemoryPressure) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var title: String {
        switch self {
        case .normal: "Normal"
        case .warning: "Yüksek"
        case .critical: "Kritik"
        }
    }
}

/// Tek bir örnekleme anındaki bellek kullanım bilgisi (bayt cinsinden).
struct MemorySnapshot: Sendable, Equatable {
    var total: UInt64
    /// Uygulama belleği + wired + sıkıştırılmış.
    var used: UInt64
    /// Hiç kullanılmayan (free list) sayfalar.
    var free: UInt64
    /// Yeni tahsisler için kullanılabilir bellek (toplam - kullanılan).
    var available: UInt64
    var appMemory: UInt64
    var wired: UInt64
    var compressed: UInt64
    /// Purgeable + speculative (geri kazanılabilir) sayfalar.
    var cached: UInt64
    var swapUsed: UInt64
    var swapTotal: UInt64
    var pressure: MemoryPressure

    var usage: Double {
        total > 0 ? Double(used) / Double(total) : 0
    }

    static let empty = MemorySnapshot(
        total: 0, used: 0, free: 0, available: 0, appMemory: 0, wired: 0,
        compressed: 0, cached: 0, swapUsed: 0, swapTotal: 0, pressure: .normal
    )
}

/// Bağlı bir disk / volume.
struct VolumeInfo: Sendable, Identifiable, Hashable {
    var id: String { mountPath }
    var name: String
    var mountPath: String
    var total: UInt64
    var available: UInt64
    var isReadOnly: Bool
    var isRemovable: Bool
    var isInternal: Bool
    var format: String

    var used: UInt64 { total > available ? total - available : 0 }
    var usage: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

/// Bir ağ arayüzünün sayaçları.
struct NetworkInterface: Sendable, Identifiable, Hashable {
    var id: String { name }
    var name: String
    var address: String?
    var receivedBytes: UInt64
    var sentBytes: UInt64
    var isUp: Bool
    var isLoopback: Bool
    /// Bu örnekleme aralığında alınan bayt.
    var receivedDelta: UInt64
    /// Bu örnekleme aralığında gönderilen bayt.
    var sentDelta: UInt64
}

/// Tek bir örnekleme anındaki ağ kullanım bilgisi.
struct NetworkSnapshot: Sendable, Equatable {
    /// Bayt / saniye.
    var downloadRate: UInt64
    /// Bayt / saniye.
    var uploadRate: UInt64
    var totalReceived: UInt64
    var totalSent: UInt64
    var activeInterface: NetworkInterface?
    var interfaces: [NetworkInterface]

    static let empty = NetworkSnapshot(
        downloadRate: 0, uploadRate: 0, totalReceived: 0, totalSent: 0,
        activeInterface: nil, interfaces: []
    )
}

/// Tek bir örnekleme anındaki disk okuma/yazma bilgisi.
struct DiskIOSnapshot: Sendable, Equatable {
    /// Bayt / saniye.
    var readRate: UInt64
    /// Bayt / saniye.
    var writeRate: UInt64
    var totalRead: UInt64
    var totalWritten: UInt64
    var readOperations: UInt64
    var writeOperations: UInt64

    static let empty = DiskIOSnapshot(
        readRate: 0, writeRate: 0, totalRead: 0, totalWritten: 0,
        readOperations: 0, writeOperations: 0
    )
}

/// Tüm sistem göstergelerinin tek bir andaki görüntüsü.
struct SystemSnapshot: Sendable, Equatable {
    var timestamp: Date
    var cpu: CPUSnapshot
    var memory: MemorySnapshot
    var volumes: [VolumeInfo]
    var diskIO: DiskIOSnapshot
    var network: NetworkSnapshot
}

/// Grafiklerde kullanılan tek bir zaman serisi noktası.
struct MetricSample: Sendable, Identifiable, Hashable {
    var id: Date { date }
    var date: Date
    var value: Double
}
