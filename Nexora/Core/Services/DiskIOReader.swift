import Foundation
import IOKit

/// Blok depolama sürücülerinin toplam okuma/yazma sayaçları.
struct DiskIOCounters: Sendable, Equatable {
    var bytesRead: UInt64
    var bytesWritten: UInt64
    var readOperations: UInt64
    var writeOperations: UInt64

    static let zero = DiskIOCounters(bytesRead: 0, bytesWritten: 0, readOperations: 0, writeOperations: 0)
}

/// Disk okuma/yazma etkinliğini IOKit blok depolama istatistikleriyle okur.
///
/// Her fiziksel (veya sanal) blok aygıtı bir IOBlockStorageDriver ile temsil
/// edilir; aynı aygıtın birden fazla BSD adı (bölüm, kapsayıcı) olabileceği
/// için doğrudan sürücüler sayılır ve her aygıt yalnızca bir kez hesaba katılır.
enum DiskIOReader {
    private static let statisticsKey = "Statistics"
    private static let bytesReadKey = "Bytes (Read)"
    private static let bytesWrittenKey = "Bytes (Write)"
    private static let readOperationsKey = "Operations (Read)"
    private static let writeOperationsKey = "Operations (Write)"

    static func read() -> DiskIOCounters {
        guard let matching = IOServiceMatching("IOBlockStorageDriver") else { return .zero }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return .zero
        }
        defer { IOObjectRelease(iterator) }

        var totals = DiskIOCounters.zero
        var entry = IOIteratorNext(iterator)
        while entry != 0 {
            if let statistics = IORegistryEntryCreateCFProperty(
                entry,
                statisticsKey as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? [String: Any] {
                totals.bytesRead &+= number(statistics, bytesReadKey)
                totals.bytesWritten &+= number(statistics, bytesWrittenKey)
                totals.readOperations &+= number(statistics, readOperationsKey)
                totals.writeOperations &+= number(statistics, writeOperationsKey)
            }
            IOObjectRelease(entry)
            entry = IOIteratorNext(iterator)
        }
        return totals
    }

    private static func number(_ dictionary: [String: Any], _ key: String) -> UInt64 {
        (dictionary[key] as? NSNumber)?.uint64Value ?? 0
    }
}

/// İki örnekleme arasındaki disk okuma/yazma hızları (saf hesaplama).
enum DiskIORate {
    static func snapshot(previous: DiskIOCounters?, current: DiskIOCounters, interval: TimeInterval) -> DiskIOSnapshot {
        guard let previous, interval > 0 else {
            return DiskIOSnapshot(
                readRate: 0,
                writeRate: 0,
                totalRead: current.bytesRead,
                totalWritten: current.bytesWritten,
                readOperations: current.readOperations,
                writeOperations: current.writeOperations
            )
        }
        // Sayaç sıfırlanmasına (aygıtın kaldırılması vb.) karşı koruma.
        let readDelta: UInt64 = current.bytesRead >= previous.bytesRead ? current.bytesRead - previous.bytesRead : 0
        let writeDelta: UInt64 = current.bytesWritten >= previous.bytesWritten ? current.bytesWritten - previous.bytesWritten : 0
        return DiskIOSnapshot(
            readRate: UInt64(Double(readDelta) / interval),
            writeRate: UInt64(Double(writeDelta) / interval),
            totalRead: current.bytesRead,
            totalWritten: current.bytesWritten,
            readOperations: current.readOperations,
            writeOperations: current.writeOperations
        )
    }
}
