import Foundation

/// Dosya silme işlemleri için güvenlik kuralları.
///
/// Tüm silme istekleri bu denetimden geçer; kural ihlali yalnızca reddedilir,
/// hiçbir zaman "sessizce" devam edilmez.
enum PathGuard {
    /// Hiçbir koşulda dokunulmayan sistem kökleri.
    static let protectedPrefixes: [String] = [
        "/System",
        "/usr",
        "/bin",
        "/sbin",
        "/dev",
        "/cores",
        "/etc",
        "/var/db",
        "/private/var/db",
        "/var/vm",
        "/private/var/vm",
        "/Library/Apple",
        "/Library/SystemExtensions",
        "/Library/Extensions",
        "/Library/Security",
        "/Library/Keychains",
        "/Library/StagedExtensions",
        "/Volumes/Preboot",
        "/System/Volumes/Preboot",
        "/.vol"
    ]

    /// Kendisi silinemeyecek, yalnızca içindeki öğelerin silinebildiği üst klasörler.
    static func protectedContainers(home: URL = SystemPaths.home) -> [String] {
        let library = home.appendingPathComponent("Library").path
        return [
            "/Applications",
            "/Applications/Utilities",
            "/Library",
            "/Library/Application Support",
            "/Library/Preferences",
            "/Library/LaunchAgents",
            "/Library/LaunchDaemons",
            home.path,
            home.appendingPathComponent("Applications").path,
            library,
            "\(library)/Application Support",
            "\(library)/Application Scripts",
            "\(library)/Caches",
            "\(library)/Containers",
            "\(library)/Cookies",
            "\(library)/Group Containers",
            "\(library)/HTTPStorages",
            "\(library)/LaunchAgents",
            "\(library)/Logs",
            "\(library)/Logs/DiagnosticReports",
            "\(library)/Preferences",
            "\(library)/Saved Application State",
            "\(library)/WebKit",
            NSTemporaryDirectory()
        ]
    }

    /// Bir yolun korunan sistem alanında olup olmadığını döndürür.
    static func isProtected(_ path: String) -> Bool {
        guard path.hasPrefix("/") else { return true }
        if path == "/" { return true }
        return protectedPrefixes.contains { prefix in
            path == prefix || path.hasPrefix(prefix + "/")
        }
    }

    /// Yolun, izin verilen kök klasörlerden birinin **doğrudan altında** olup olmadığını denetler.
    /// Kök klasörün kendisi silinemez; yalnızca içindeki öğeler silinebilir.
    static func isInsideAllowedRoot(_ path: String, allowedRoots: [String]) -> Bool {
        allowedRoots.contains { root in
            path.hasPrefix(root == "/" ? "/" : root + "/") && path != root
        }
    }

    /// Silme öncesi tam doğrulama.
    ///
    /// - Parameters:
    ///   - url: Silinmek istenen öğe.
    ///   - allowedRoots: Öğenin bulunması gereken kök klasörler.
    ///   - ownBundlePath: Uygulamanın kendi bundle yolu (korunur).
    ///   - ownBundleIdentifier: Uygulamanın kendi bundle kimliği (kendi verileri korunur).
    static func validateForDeletion(
        _ url: URL,
        allowedRoots: [URL],
        ownBundlePath: String? = SystemPaths.ownBundleURL.path,
        ownBundleIdentifier: String? = SystemPaths.ownBundleIdentifier,
        home: URL = SystemPaths.home
    ) -> Result<Void, NexoraError> {
        let rawPath = url.standardizedFileURL.path
        let resolvedPath = url.resolvingSymlinksInPath().standardizedFileURL.path
        let roots = allowedRoots.map { $0.resolvingSymlinksInPath().standardizedFileURL.path }
        let containers = Set(protectedContainers(home: home).map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path })

        for path in Set([rawPath, resolvedPath]) {
            guard path.hasPrefix("/"), path != "/" else {
                return .failure(.invalidPath(path: path))
            }
            guard !isProtected(path) else {
                return .failure(.protectedPath(path: path))
            }
            guard !containers.contains(path) else {
                return .failure(.protectedPath(path: path))
            }
            guard isInsideAllowedRoot(path, allowedRoots: roots) else {
                return .failure(.invalidPath(path: path))
            }
            if let ownBundlePath {
                let ownResolved = URL(fileURLWithPath: ownBundlePath).resolvingSymlinksInPath().path
                if path == ownResolved || path.hasPrefix(ownResolved + "/") {
                    return .failure(.protectedPath(path: path))
                }
            }
            if let ownBundleIdentifier, path.contains(ownBundleIdentifier) {
                return .failure(.protectedPath(path: path))
            }
        }
        return .success(())
    }
}
