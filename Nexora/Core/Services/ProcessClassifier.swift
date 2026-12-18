import Darwin
import Foundation

/// Çalışan bir uygulamanın (AppKit) özet bilgisi.
struct RunningAppInfo: Sendable, Hashable {
    var pid: Int32
    var bundleIdentifier: String?
    var name: String?
    var bundlePath: String?
    /// NSApplication.ActivationPolicy.regular: Finder'da görünen normal uygulama.
    var isRegular: Bool
}

/// Bir sürecin sınıflandırma sonucu.
struct ProcessClassification: Sendable, Equatable {
    var isSystem: Bool
    var kind: ProcessKind
    var isProtected: Bool
    var protectionReason: String?
}

/// Süreçleri "macOS sistemi" / "kullanıcı uygulaması" olarak ayırır ve
/// sonlandırılması sakıncalı süreçleri belirler. Saf, test edilebilir kurallar.
enum ProcessClassifier {
    /// macOS sistem bileşenlerinin bulunduğu yol önekleri.
    static let systemPathPrefixes: [String] = [
        "/System/",
        "/usr/",
        "/bin/",
        "/sbin/",
        "/dev/",
        "/cores/",
        "/Library/Apple/",
        "/Library/Developer/CommandLineTools/",
        "/Library/SystemExtensions/",
        "/private/var/db/",
        "/var/db/",
        "/private/var/root/",
        "/var/root/",
        "/System/Volumes/Preboot/",
        "/Volumes/Preboot/"
    ]

    /// Yolu bilinmeyen root süreçler için ek koruma listesi.
    static let criticalProcessNames: Set<String> = [
        "kernel_task", "launchd", "WindowServer", "loginwindow", "logd", "configd",
        "powerd", "diskarbitrationd", "fseventsd", "opendirectoryd", "securityd",
        "cfprefsd", "lsd", "runningboardd", "backboardd", "coreservicesd", "notifyd",
        "distnoted", "hidd", "bluetoothd", "airportd", "watchdogd", "systemstats",
        "UserEventAgent", "thermalmonitord", "syspolicyd", "amfid", "sandboxd",
        "mds", "mdworker", "spindump", "ReportCrash", "ReportMemoryException"
    ]

    /// Çekirdeğin "sistem süreci" bayrağı (P_SYSTEM).
    static let systemFlag: Int32 = 0x200

    static func isSystemPath(_ path: String?) -> Bool {
        guard let path else { return false }
        return systemPathPrefixes.contains { path.hasPrefix($0) }
    }

    /// Bir uygulama paketinin içindeki yoldan paket yolunu çıkarır.
    /// Örn. /Applications/Foo.app/Contents/MacOS/Foo -> /Applications/Foo.app
    static func bundlePath(fromPath path: String?) -> String? {
        guard let path, let range = path.range(of: ".app/") else { return nil }
        return String(path[path.startIndex..<range.lowerBound]) + ".app"
    }

    static func classify(
        pid: Int32,
        path: String?,
        uid: UInt32,
        flags: Int32,
        command: String,
        runningApp: RunningAppInfo?,
        selfPID: Int32
    ) -> ProcessClassification {
        let pathIsSystem = isSystemPath(path)
        let flaggedSystem = flags & systemFlag != 0
        let isAppleIdentifier = runningApp?.bundleIdentifier?.hasPrefix("com.apple.") ?? false
        let isApplePath = path.map { $0.contains("/com.apple.") } ?? false
        let isRootWithoutPath = path == nil && uid == 0
        let isSystem = pathIsSystem || flaggedSystem || isRootWithoutPath
            || (uid == 0 && (isAppleIdentifier || isApplePath))

        let bundlePath = runningApp?.bundlePath ?? bundlePath(fromPath: path)
        let isApplication = (runningApp?.isRegular ?? false) || bundlePath != nil
        let kind: ProcessKind = isApplication ? .application : .process

        if pid == selfPID {
            return ProcessClassification(
                isSystem: isSystem,
                kind: kind,
                isProtected: true,
                protectionReason: "Nexora'nın kendi süreci"
            )
        }
        if pid == 0 {
            return ProcessClassification(
                isSystem: true,
                kind: .process,
                isProtected: true,
                protectionReason: "Çekirdek süreci"
            )
        }
        if isSystem {
            return ProcessClassification(
                isSystem: true,
                kind: kind,
                isProtected: true,
                protectionReason: "macOS sistem süreci"
            )
        }
        if criticalProcessNames.contains(command) {
            return ProcessClassification(
                isSystem: true,
                kind: kind,
                isProtected: true,
                protectionReason: "Kritik sistem süreci"
            )
        }
        return ProcessClassification(isSystem: false, kind: kind, isProtected: false, protectionReason: nil)
    }
}
