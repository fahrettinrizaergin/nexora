import Darwin
import Foundation

enum HostMemorySampler {
    /// `host_statistics64` ve ilgili `sysctl` değerlerinden bellek görüntüsü üretir.
    static func read() -> MemorySnapshot? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        let page = UInt64(pageSize)

        let total = Sysctl.uint64("hw.memsize") ?? 0
        let free = UInt64(stats.free_count) * page
        let wired = UInt64(stats.wire_count) * page
        let compressed = UInt64(stats.compressor_page_count) * page
        let internalPages = UInt64(stats.internal_page_count) * page
        let purgeable = UInt64(stats.purgeable_count) * page
        let speculative = UInt64(stats.speculative_count) * page

        // Activity Monitor ile aynı formül: uygulama belleği + wired + sıkıştırılmış.
        let appMemory = internalPages > purgeable ? internalPages - purgeable : 0
        let used = min(total, appMemory &+ wired &+ compressed)
        let available = total > used ? total - used : 0

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        let swapOK = sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0

        let pressureLevel = Sysctl.integer("kern.memorystatus_vm_pressure_level") ?? 1
        let pressure = MemoryPressure(rawValue: pressureLevel) ?? (pressureLevel > 1 ? .critical : .normal)

        return MemorySnapshot(
            total: total,
            used: used,
            free: free,
            available: available,
            appMemory: appMemory,
            wired: wired,
            compressed: compressed,
            cached: purgeable &+ speculative,
            swapUsed: swapOK ? swap.xsu_used : 0,
            swapTotal: swapOK ? swap.xsu_total : 0,
            pressure: pressure
        )
    }
}
