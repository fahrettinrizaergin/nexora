import Foundation

/// Uygulama genelinde kullanılan merkezi hata tipi.
///
/// Her hata kullanıcıya gösterilebilecek anlaşılır bir açıklama ve
/// mümkün olduğunda bir çözüm önerisi taşır.
enum NexoraError: LocalizedError, Sendable, Equatable {
    case permissionDenied(operation: String, detail: String)
    case protectedProcess(name: String, reason: String)
    case selfTermination
    case processNotFound(pid: Int32)
    case operationFailed(operation: String, detail: String)
    case protectedPath(path: String)
    case invalidPath(path: String)
    case scanFailed(location: String, detail: String)
    case cancelled
    case helperFailed(detail: String)

    var errorDescription: String? {
        switch self {
        case let .permissionDenied(operation, detail):
            "\(operation) için yetki yetersiz: \(detail)"
        case let .protectedProcess(name, reason):
            "“\(name)” sonlandırılamaz: \(reason)"
        case .selfTermination:
            "Nexora kendi sürecini sonlandıramaz."
        case let .processNotFound(pid):
            "PID \(pid) ile bir süreç bulunamadı (zaten sonlanmış olabilir)."
        case let .operationFailed(operation, detail):
            "\(operation) başarısız oldu: \(detail)"
        case let .protectedPath(path):
            "Korunan sistem yoluna dokunulamaz: \(path)"
        case let .invalidPath(path):
            "Geçersiz veya izin verilmeyen yol: \(path)"
        case let .scanFailed(location, detail):
            "\(location) taranamadı: \(detail)"
        case .cancelled:
            "İşlem kullanıcı tarafından iptal edildi."
        case let .helperFailed(detail):
            "Yetkili yardımcı komut başarısız oldu: \(detail)"
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .permissionDenied:
            "macOS yönetici parolasını onaylayarak işlemi yönetici yetkisiyle yineleyebilirsiniz."
        case .protectedProcess:
            "macOS sistem süreçleri kararlılık için korunur; yalnızca kullanıcı uygulamaları sonlandırılabilir."
        case .selfTermination:
            "Uygulamayı kapatmak için Cmd+Q kullanın."
        case .processNotFound:
            "Listeyi yenileyip yeniden deneyin."
        case .operationFailed, .helperFailed:
            "Listeyi yenileyip yeniden deneyin; sorun sürüyorsa uygulama günlüklerine bakın."
        case .protectedPath, .invalidPath:
            "Bu öğe güvenlik nedeniyle değiştirilemez."
        case .scanFailed:
            "Konum erişilemez olabilir; yeniden taramayı deneyin."
        case .cancelled:
            nil
        }
    }
}

/// POSIX hata kodunu kullanıcıya gösterilebilir metne çevirir.
enum POSIXErrorText {
    static func message(for code: Int32) -> String {
        guard let cString = strerror(code) else { return "errno \(code)" }
        return String(cString: cString)
    }
}
