import Darwin
import Foundation

/// `getifaddrs` ile okunan ham arayüz sayaçları.
struct RawInterfaceCounters: Sendable, Hashable {
    var name: String
    var received: UInt64
    var sent: UInt64
    var isUp: Bool
    var isLoopback: Bool
    var address: String?
}

enum NetworkInterfaceReader {
    /// Tüm ağ arayüzlerinin bayt sayaçlarını ve IP adreslerini okur.
    static func read() -> [RawInterfaceCounters] {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return [] }
        defer { freeifaddrs(head) }

        var byName: [String: RawInterfaceCounters] = [:]
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let interface = current.pointee
            let name = String(cString: interface.ifa_name)
            let flags = interface.ifa_flags
            var entry = byName[name] ?? RawInterfaceCounters(
                name: name,
                received: 0,
                sent: 0,
                isUp: flags & UInt32(IFF_UP) != 0,
                isLoopback: flags & UInt32(IFF_LOOPBACK) != 0,
                address: nil
            )

            if let address = interface.ifa_addr {
                let family = Int32(address.pointee.sa_family)
                switch family {
                case AF_LINK:
                    if let data = interface.ifa_data {
                        let counters = data.assumingMemoryBound(to: if_data.self).pointee
                        entry.received = UInt64(counters.ifi_ibytes)
                        entry.sent = UInt64(counters.ifi_obytes)
                    }
                case AF_INET, AF_INET6:
                    // IPv4 adresi varsa onu tercih et; yoksa IPv6 adresini kullan.
                    if entry.address == nil || family == AF_INET {
                        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                        let status = getnameinfo(
                            address,
                            socklen_t(address.pointee.sa_len),
                            &host,
                            socklen_t(host.count),
                            nil,
                            0,
                            NI_NUMERICHOST
                        )
                        if status == 0 {
                            entry.address = host.withUnsafeBufferPointer { pointer in
                                guard let base = pointer.baseAddress else { return nil }
                                return CStringBuffer.string(from: base, maxLength: host.count)
                            }
                        }
                    }
                default:
                    break
                }
            }

            byName[name] = entry
            pointer = interface.ifa_next
        }
        return Array(byName.values)
    }
}
