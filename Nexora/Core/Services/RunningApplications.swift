import AppKit
import Foundation

/// NSWorkspace üzerinden çalışan uygulamaların bilgilerini toplar.
/// AppKit ana iş parçacığına bağlı olduğu için MainActor izole edilmiştir.
@MainActor
enum RunningApplications {
    static func snapshot() -> [Int32: RunningAppInfo] {
        var result: [Int32: RunningAppInfo] = [:]
        for app in NSWorkspace.shared.runningApplications {
            let pid = app.processIdentifier
            guard pid > 0 else { continue }
            result[pid] = RunningAppInfo(
                pid: pid,
                bundleIdentifier: app.bundleIdentifier,
                name: app.localizedName,
                bundlePath: app.bundleURL?.path,
                isRegular: app.activationPolicy == .regular
            )
        }
        return result
    }

    /// Çalışan uygulamaların bundle kimlikleri (küçük harfe çevrilmiş).
    static func bundleIdentifiers() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier?.lowercased() })
    }

    /// Çalışan uygulamaların adları (küçük harfe çevrilmiş).
    static func names() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap { $0.localizedName?.lowercased() })
    }

    /// Belirli bir süreç kimliği için çalışan uygulama.
    static func application(pid: Int32) -> NSRunningApplication? {
        NSRunningApplication(processIdentifier: pid)
    }
}
