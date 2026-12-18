import Darwin
import Foundation

/// `host_processor_info` ile okunan ham CPU zamanlayıcı sayaçları.
struct CPUTicks: Sendable, Equatable {
    var user: UInt64
    var system: UInt64
    var idle: UInt64
    var nice: UInt64

    var total: UInt64 { user &+ system &+ idle &+ nice }
}

/// İki örnekleme arasındaki CPU kullanım oranları.
struct CPUUsage: Sendable, Equatable {
    var total: Double
    var user: Double
    var system: Double
    var idle: Double

    static let zero = CPUUsage(total: 0, user: 0, system: 0, idle: 1)
}

enum HostCPUSampler {
    /// Anlık CPU sayaçlarını okur.
    static func read() -> CPUTicks? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<natural_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let ticks = info.cpu_ticks
        return CPUTicks(
            user: UInt64(ticks.0),
            system: UInt64(ticks.1),
            idle: UInt64(ticks.2),
            nice: UInt64(ticks.3)
        )
    }

    /// İki sayaç arasındaki farktan kullanım oranlarını hesaplar (saf fonksiyon).
    static func usage(previous: CPUTicks, current: CPUTicks) -> CPUUsage {
        // Sayaç sıfırlanmasına (yeni önyükleme) karşı koruma.
        guard current.total > previous.total else { return .zero }
        let totalDelta = current.total - previous.total

        func delta(_ current: UInt64, _ previous: UInt64) -> Double {
            current >= previous ? Double(current - previous) / Double(totalDelta) : 0
        }

        let user = delta(current.user, previous.user) + delta(current.nice, previous.nice)
        let system = delta(current.system, previous.system)
        let idle = delta(current.idle, previous.idle)
        return CPUUsage(
            total: min(1, max(0, user + system)),
            user: min(1, max(0, user)),
            system: min(1, max(0, system)),
            idle: min(1, max(0, idle))
        )
    }

    /// Çekirdek sayıları ve işlemci modeli.
    static func hardwareInfo() -> (logical: Int, physical: Int, model: String) {
        (
            Sysctl.integer("hw.logicalcpu") ?? ProcessInfo.processInfo.processorCount,
            Sysctl.integer("hw.physicalcpu") ?? ProcessInfo.processInfo.activeProcessorCount,
            Sysctl.string("machdep.cpu.brand_string") ?? "Bilinmeyen işlemci"
        )
    }
}
