import Foundation

/// Uygulama kataloğunun taranma sonucu.
struct AppCatalogResult: Sendable {
    var apps: [InstalledApp]
    /// Uygulama klasörlerinden en az biri okunabildiyse true.
    var isReadable: Bool
}

/// Kurulu uygulamaları tarar. Hem App Uninstaller hem System Cleaner tarafından kullanılır.
actor AppCatalog {
    /// Kullanıcının kurduğu uygulamalar (/Applications, ~/Applications).
    ///
    /// Boyutlar burada hesaplanmaz; liste hemen döner. Boyutlar için
    /// sizes(for:) ayrıca ve paralel olarak çağrılır.
    func userApps() -> AppCatalogResult {
        var seen = Set<String>()
        var apps: [InstalledApp] = []
        var readableDirectories = 0
        for directory in SystemPaths.applicationDirectories {
            guard let entries = try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else { continue }
            readableDirectories += 1

            for entry in entries where entry.pathExtension == "app" {
                let resolved = entry.resolvingSymlinksInPath().path
                guard !seen.contains(resolved) else { continue }
                guard let identity = AppIdentity(bundleURL: entry) else { continue }
                seen.insert(resolved)
                apps.append(
                    InstalledApp(
                        name: identity.name,
                        bundleIdentifier: identity.bundleIdentifier,
                        version: Self.version(of: entry),
                        bundleURL: entry,
                        size: 0,
                        isProtected: identity.bundleIdentifier.caseInsensitiveCompare(SystemPaths.ownBundleIdentifier) == .orderedSame
                            || resolved == SystemPaths.ownBundleURL.resolvingSymlinksInPath().path
                    )
                )
            }
        }
        return AppCatalogResult(
            apps: apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending },
            isReadable: readableDirectories > 0
        )
    }

    /// Uygulama paketlerinin boyutlarını paralel olarak hesaplar.
    func sizes(for apps: [InstalledApp]) async -> [InstalledApp.ID: UInt64] {
        await withTaskGroup(of: (InstalledApp.ID, UInt64).self) { group in
            for app in apps {
                group.addTask {
                    (app.id, FileSizeCalculator.size(of: app.bundleURL).bytes)
                }
            }
            var result: [InstalledApp.ID: UInt64] = [:]
            for await (id, size) in group {
                result[id] = size
            }
            return result
        }
    }

    /// Kullanıcı ve sistem uygulamalarının kimlikleri.
    func allIdentities() -> [AppIdentity] {
        var seen = Set<String>()
        var identities: [AppIdentity] = []
        let directories = SystemPaths.applicationDirectories
            + SystemPaths.systemApplicationDirectories
            + [URL(fileURLWithPath: "/System/Library/CoreServices")]
        for directory in directories {
            guard let entries = try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }
            for entry in entries where entry.pathExtension == "app" {
                let resolved = entry.resolvingSymlinksInPath().path
                guard !seen.contains(resolved), let identity = AppIdentity(bundleURL: entry) else { continue }
                seen.insert(resolved)
                identities.append(identity)
            }
        }
        return identities
    }

    /// Kurulu tüm uygulamaların bundle kimlikleri (küçük harf).
    func bundleIdentifiers() async -> Set<String> {
        Set(allIdentities().map { $0.bundleIdentifier.lowercased() })
    }

    private static func version(of bundleURL: URL) -> String {
        guard let info = Bundle(url: bundleURL)?.infoDictionary else { return "—" }
        return (info["CFBundleShortVersionString"] as? String)
            ?? (info["CFBundleVersion"] as? String)
            ?? "—"
    }
}
