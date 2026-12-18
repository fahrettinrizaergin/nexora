import Foundation

enum TransportProtocol: String, Sendable, CaseIterable, Identifiable {
    case tcp = "TCP"
    case udp = "UDP"

    var id: String { rawValue }
}

/// Soket bağlantı durumu.
enum ConnectionState: Sendable, Hashable {
    case closed
    case listen
    case synSent
    case synReceived
    case established
    case closeWait
    case finWait1
    case closing
    case lastAck
    case finWait2
    case timeWait
    case reserved
    /// UDP: uzak uçla eşleşmiş.
    case connected
    /// UDP: bağlantısız.
    case unbound
    case unknown

    var title: String {
        switch self {
        case .closed: "Kapalı"
        case .listen: "Dinliyor"
        case .synSent: "SYN Gönderildi"
        case .synReceived: "SYN Alındı"
        case .established: "Kurulu"
        case .closeWait: "Kapatma Bekliyor"
        case .finWait1: "FIN Bekliyor (1)"
        case .closing: "Kapanıyor"
        case .lastAck: "Son ACK"
        case .finWait2: "FIN Bekliyor (2)"
        case .timeWait: "TIME_WAIT"
        case .reserved: "Ayrılmış"
        case .connected: "Bağlı"
        case .unbound: "Bağlantısız"
        case .unknown: "—"
        }
    }

    /// TCP soket durumu (`TSI_S_*`).
    static func tcp(_ raw: Int16) -> ConnectionState {
        switch raw {
        case 0: .closed
        case 1: .listen
        case 2: .synSent
        case 3: .synReceived
        case 4: .established
        case 5: .closeWait
        case 6: .finWait1
        case 7: .closing
        case 8: .lastAck
        case 9: .finWait2
        case 10: .timeWait
        case 11: .reserved
        default: .unknown
        }
    }

    /// UDP soket durumu (`soi_state` içindeki `SS_ISCONNECTED` bayrağı).
    static func udp(_ raw: Int16) -> ConnectionState {
        raw & 0x0002 != 0 ? .connected : .unbound
    }
}

/// Bir portu kullanan soket.
struct PortEntry: Sendable, Identifiable, Hashable {
    var id: String { "\(pid)-\(fd)" }

    var fd: Int32
    var port: UInt16
    var transportProtocol: TransportProtocol
    var localAddress: String
    var remoteAddress: String?
    var remotePort: UInt16?
    var processName: String
    var pid: Int32
    var state: ConnectionState
    var applicationName: String?
    var bundleIdentifier: String?
    var processPath: String?
    var isSystem: Bool
    var isProtected: Bool
    var protectionReason: String?

    var remoteDisplay: String {
        guard let remoteAddress, let remotePort, remotePort > 0 else { return "—" }
        return "\(remoteAddress):\(remotePort)"
    }

    var applicationDisplay: String { applicationName ?? processName }
    var localDisplay: String { "\(localAddress):\(port)" }
}
