import Foundation

/// Bayt, hız ve yüzde değerlerini kullanıcıya gösterilebilir metne çevirir.
enum Format {
    /// Dosya boyutu: `1,2 GB`.
    static func bytes(_ value: UInt64) -> String {
        Int64(clamping: value).formatted(.byteCount(style: .file))
    }

    /// Bellek boyutu: `1,2 GB` (ikili taban).
    static func memory(_ value: UInt64) -> String {
        Int64(clamping: value).formatted(.byteCount(style: .memory))
    }

    /// Aktarım hızı: `1,2 MB/sn`.
    static func rate(_ bytesPerSecond: UInt64) -> String {
        "\(bytes(bytesPerSecond))/sn"
    }

    /// Yüzde: `0...1` aralığındaki değeri `%12` biçiminde yazar.
    static func percent(_ ratio: Double, fractionDigits: Int = 0) -> String {
        ratio.formatted(.percent.precision(.fractionLength(fractionDigits)))
    }

    /// Yüzde: `0...100` aralığındaki değeri `%12` biçiminde yazar.
    static func percentValue(_ value: Double, fractionDigits: Int = 1) -> String {
        (value / 100).formatted(.percent.precision(.fractionLength(fractionDigits)))
    }

    /// Kısa göreli zaman: `az önce`, `12 sn önce`, `3 dk önce`.
    static func relativeTime(since date: Date, now: Date = Date()) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        switch seconds {
        case ..<5: return "az önce"
        case ..<60: return "\(Int(seconds)) sn önce"
        case ..<3600: return "\(Int(seconds / 60)) dk önce"
        case ..<86_400: return "\(Int(seconds / 3600)) sa önce"
        default: return "\(Int(seconds / 86_400)) gün önce"
        }
    }

    /// Saat:dakika:saniye.
    static func clockTime(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .standard)
    }
}
