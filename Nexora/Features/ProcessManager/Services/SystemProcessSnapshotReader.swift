import Foundation

/// Apple top aracından okunan, çekirdeğin root olmayan uygulamalara
/// kapattığı süreç istatistikleri.
struct SystemProcessStats: Sendable, Hashable {
    var cpuUsage: Double
    var memoryBytes: UInt64
}

/// top çıktısını ayrıştıran saf fonksiyonlar.
enum TopOutputParser {
    /// top -stats pid,cpu,mem biçimindeki çıktıyı sözlüğe çevirir.
    /// Birden fazla örnekleme varsa son tablo kullanılır.
    static func parse(_ text: String) -> [Int32: SystemProcessStats] {
        var result: [Int32: SystemProcessStats] = [:]
        for line in text.split(separator: "\n") {
            if line.hasPrefix("PID") {
                result.removeAll(keepingCapacity: true)
                continue
            }
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard parts.count >= 3, let pid = Int32(parts[0]), let cpu = Double(parts[1]) else { continue }
            result[pid] = SystemProcessStats(cpuUsage: cpu, memoryBytes: parseMemory(String(parts[2])))
        }
        return result
    }

    /// "1236M+", "6560K", "1.2G" gibi değerleri bayta çevirir.
    static func parseMemory(_ text: String) -> UInt64 {
        let number = text.prefix { $0.isNumber || $0 == "." }
        guard let value = Double(number) else { return 0 }
        let suffix = text.dropFirst(number.count).first
        let multiplier: Double = switch suffix {
        case "K": 1024
        case "M": 1024 * 1024
        case "G": 1024 * 1024 * 1024
        case "T": 1024 * 1024 * 1024 * 1024
        default: 1
        }
        return UInt64(value * multiplier)
    }
}

/// Sistem süreçlerinin CPU ve bellek bilgisini Apple'ın top aracıyla okur.
///
/// macOS çekirdeği, root olmayan uygulamaların başka kullanıcılara (özellikle
/// root'a) ait süreçlerin görev bilgilerini okumasına izin vermez. Bu nedenle
/// yalnızca "sistem süreçleri" görünümü açıkken, setuid çalışan /usr/bin/top
/// üzerinden tamamlayıcı veri alınır. Parola istemi gerekmez.
actor SystemProcessSnapshotReader {
    private let executablePath = "/usr/bin/top"

    func read() async -> [Int32: SystemProcessStats] {
        let path = executablePath
        return await Task.detached(priority: .utility) {
            Self.readSnapshot(executablePath: path)
        }.value
    }

    nonisolated private static func readSnapshot(executablePath: String) -> [Int32: SystemProcessStats] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = ["-l", "2", "-s", "1", "-n", "4096", "-stats", "pid,cpu,mem"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            Log.process.error("top çalıştırılamadı: \(error.localizedDescription, privacy: .public)")
            return [:]
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            Log.process.error("top başarısız çıkış kodu: \(process.terminationStatus)")
            return [:]
        }
        return TopOutputParser.parse(String(decoding: data, as: UTF8.self))
    }
}
