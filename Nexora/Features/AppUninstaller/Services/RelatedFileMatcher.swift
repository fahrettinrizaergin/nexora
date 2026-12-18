import Foundation

/// Bir uygulamanın kimlik bilgileri (eşleştirme için).
struct AppIdentity: Sendable, Hashable {
    var bundleIdentifier: String
    var name: String
    var executableName: String
    var bundleURL: URL

    init(bundleIdentifier: String, name: String, executableName: String, bundleURL: URL) {
        self.bundleIdentifier = bundleIdentifier
        self.name = name
        self.executableName = executableName
        self.bundleURL = bundleURL
    }

    /// Uygulama paketinden kimlik bilgilerini okur.
    init?(bundleURL: URL) {
        guard let bundle = Bundle(url: bundleURL) else { return nil }
        let info = bundle.infoDictionary ?? [:]
        let identifier = (info["CFBundleIdentifier"] as? String) ?? bundle.bundleIdentifier ?? ""
        guard !identifier.isEmpty else { return nil }
        let fallbackName = bundleURL.deletingPathExtension().lastPathComponent
        let displayName = (info["CFBundleDisplayName"] as? String)
            ?? (info["CFBundleName"] as? String)
            ?? fallbackName
        let executable = (info["CFBundleExecutable"] as? String) ?? fallbackName
        self.init(bundleIdentifier: identifier, name: displayName, executableName: executable, bundleURL: bundleURL)
    }

    init(_ app: InstalledApp) {
        self.init(
            bundleIdentifier: app.bundleIdentifier,
            name: app.name,
            executableName: app.bundleURL.deletingPathExtension().lastPathComponent,
            bundleURL: app.bundleURL
        )
    }

    /// Bundle kimliğinin ilk iki bileşeni (örn. "com.nexora").
    var vendorPrefix: String? {
        let parts = bundleIdentifier.split(separator: ".")
        guard parts.count >= 3 else { return nil }
        return parts.prefix(2).joined(separator: ".").lowercased()
    }

    /// Ada dayalı eşleştirmede kullanılabilecek adlar.
    var candidateNames: [String] {
        var seen = Set<String>()
        return [name, executableName].filter { value in
            let trimmed = value.trimmingCharacters(in: .whitespaces)
            guard trimmed.count >= 3, !seen.contains(trimmed.lowercased()) else { return false }
            seen.insert(trimmed.lowercased())
            return true
        }
    }
}

/// Bir klasördeki öğenin uygulamayla ilişkisinin nasıl değerlendirileceğini belirler.
enum SearchLocationKind: String, Sendable, Hashable, CaseIterable {
    case applicationSupport
    case caches
    case preferences
    case containers
    case groupContainers
    case logs
    case savedState
    case launchAgents
    case launchDaemons
    case webKit
    case httpStorages
    case cookies
    case applicationScripts
    case diagnosticReports

    var relatedFileKind: RelatedFileKind {
        switch self {
        case .applicationSupport: .applicationSupport
        case .caches: .cache
        case .preferences: .preferences
        case .containers: .container
        case .groupContainers: .groupContainer
        case .logs: .logs
        case .savedState: .savedState
        case .launchAgents: .launchAgent
        case .launchDaemons: .launchDaemon
        case .webKit: .webKit
        case .httpStorages: .httpStorage
        case .cookies: .cookies
        case .applicationScripts: .applicationScripts
        case .diagnosticReports: .diagnosticReport
        }
    }

    /// Dosya uzantısı tabanlı konumlar için beklenen son ek.
    var fileSuffix: String? {
        switch self {
        case .preferences, .launchAgents, .launchDaemons: ".plist"
        case .savedState: ".savedstate"
        case .cookies: ".binarycookies"
        case .httpStorages: ".binarycookies"
        default: nil
        }
    }
}

/// İlişkili dosyaların arandığı konum.
struct SearchLocation: Sendable, Identifiable, Hashable {
    var id: String { url.path }
    var url: URL
    var kind: SearchLocationKind
    /// /Library altındaki (sistem geneli) konumlar.
    var isSystemScope: Bool
}

/// Bir öğenin uygulamayla eşleşme sonucu.
struct MatchDecision: Sendable, Equatable {
    var confidence: AssociationConfidence
    var reason: String
    var isShared: Bool
}

/// Uygulama–dosya ilişkilerini belirleyen saf kurallar.
///
/// Eşleştirme önceliği:
/// 1. Bundle kimliği ile birebir eşleşme (kesin).
/// 2. Bundle kimliği öneki (olası; grup kapsayıcılarında paylaşımlı).
/// 3. Uygulama adı (olası; başka bir kurulu uygulamayla karışmıyorsa).
enum RelatedFileMatcher {
    /// Ada dayalı eşleştirmede kullanılmayacak genel adlar.
    static let genericNames: Set<String> = [
        "app", "application", "agent", "helper", "service", "daemon", "tool", "utility",
        "utilities", "updater", "installer", "launcher", "player", "editor", "viewer",
        "server", "client", "console", "terminal", "notes", "mail", "music", "photos",
        "files", "documents", "downloads", "library", "cache", "caches", "logs", "temp",
        "data", "config", "settings", "preferences", "plugins", "extensions", "scripts",
        "fonts", "themes", "sounds", "images", "icons", "local", "system", "user"
    ]

    /// Aranan tüm konumlar.
    static func locations(home: URL = SystemPaths.home) -> [SearchLocation] {
        let library = home.appendingPathComponent("Library")
        let systemLibrary = URL(fileURLWithPath: "/Library")
        return [
            SearchLocation(url: library.appendingPathComponent("Application Support"), kind: .applicationSupport, isSystemScope: false),
            SearchLocation(url: library.appendingPathComponent("Caches"), kind: .caches, isSystemScope: false),
            SearchLocation(url: library.appendingPathComponent("Preferences"), kind: .preferences, isSystemScope: false),
            SearchLocation(url: library.appendingPathComponent("Containers"), kind: .containers, isSystemScope: false),
            SearchLocation(url: library.appendingPathComponent("Group Containers"), kind: .groupContainers, isSystemScope: false),
            SearchLocation(url: library.appendingPathComponent("Logs"), kind: .logs, isSystemScope: false),
            SearchLocation(url: library.appendingPathComponent("Saved Application State"), kind: .savedState, isSystemScope: false),
            SearchLocation(url: library.appendingPathComponent("LaunchAgents"), kind: .launchAgents, isSystemScope: false),
            SearchLocation(url: library.appendingPathComponent("WebKit"), kind: .webKit, isSystemScope: false),
            SearchLocation(url: library.appendingPathComponent("HTTPStorages"), kind: .httpStorages, isSystemScope: false),
            SearchLocation(url: library.appendingPathComponent("Cookies"), kind: .cookies, isSystemScope: false),
            SearchLocation(url: library.appendingPathComponent("Application Scripts"), kind: .applicationScripts, isSystemScope: false),
            SearchLocation(url: library.appendingPathComponent("Logs/DiagnosticReports"), kind: .diagnosticReports, isSystemScope: false),
            SearchLocation(url: systemLibrary.appendingPathComponent("Application Support"), kind: .applicationSupport, isSystemScope: true),
            SearchLocation(url: systemLibrary.appendingPathComponent("Preferences"), kind: .preferences, isSystemScope: true),
            SearchLocation(url: systemLibrary.appendingPathComponent("LaunchAgents"), kind: .launchAgents, isSystemScope: true),
            SearchLocation(url: systemLibrary.appendingPathComponent("LaunchDaemons"), kind: .launchDaemons, isSystemScope: true)
        ]
    }

    /// Silme işlemi için izin verilen kök klasörler.
    static func deletionRoots(home: URL = SystemPaths.home) -> [URL] {
        locations(home: home).map(\.url) + SystemPaths.applicationDirectories
    }

    /// Bir klasör öğesinin verilen uygulamayla ilişkisini değerlendirir.
    static func match(
        entryName: String,
        location: SearchLocation,
        app: AppIdentity,
        otherApps: [AppIdentity]
    ) -> MatchDecision? {
        let name = entryName.lowercased()
        let bundleID = app.bundleIdentifier.lowercased()
        guard !bundleID.isEmpty, !name.isEmpty else { return nil }

        let suffix = location.kind.fileSuffix

        // 1. Birebir bundle kimliği eşleşmesi.
        if let suffix {
            if name == bundleID + suffix {
                return MatchDecision(confidence: .certain, reason: "Bundle kimliği eşleşmesi", isShared: false)
            }
        } else if name == bundleID {
            return MatchDecision(confidence: .certain, reason: "Bundle kimliği eşleşmesi", isShared: false)
        }

        // 2. Bundle kimliği öneki (yardımcı süreçler, uzantılar).
        if name.hasPrefix(bundleID + "."), suffix == nil || name.hasSuffix(suffix!) {
            if location.kind == .groupContainers {
                return MatchDecision(
                    confidence: .possible,
                    reason: "Uygulama grubuna ait kapsayıcı; diğer uzantılarla paylaşılıyor olabilir",
                    isShared: true
                )
            }
            return MatchDecision(
                confidence: .possible,
                reason: "Bundle kimliği öneki eşleşmesi",
                isShared: false
            )
        }

        // 3. Grup kapsayıcıları.
        if location.kind == .groupContainers {
            if name == "group." + bundleID {
                return MatchDecision(confidence: .certain, reason: "Bundle kimliği eşleşmesi", isShared: false)
            }
            if name.hasPrefix("group." + bundleID + ".") {
                return MatchDecision(
                    confidence: .possible,
                    reason: "Uygulama grubuna ait kapsayıcı; diğer uzantılarla paylaşılıyor olabilir",
                    isShared: true
                )
            }
            if let vendor = app.vendorPrefix, name == "group." + vendor || name.hasPrefix("group." + vendor + ".") {
                return MatchDecision(
                    confidence: .possible,
                    reason: "Aynı geliştiriciye ait grup kapsayıcısı; başka uygulamalarla paylaşılabilir",
                    isShared: true
                )
            }
        }

        // 4. Çökme raporları: "<Uygulama>_<tarih>.ips" biçiminde önek eşleşmesi.
        if location.kind == .diagnosticReports {
            for candidate in app.candidateNames where isUnambiguous(candidate, app: app, otherApps: otherApps) {
                let lower = candidate.lowercased()
                if name.hasPrefix(lower + "_") || name.hasPrefix(lower + "-") || name.hasPrefix(lower + " ") {
                    return MatchDecision(confidence: .possible, reason: "Uygulama adı öneki (çökme raporu)", isShared: false)
                }
            }
            return nil
        }

        // 5. Ada dayalı eşleşme.
        for candidate in app.candidateNames where isUnambiguous(candidate, app: app, otherApps: otherApps) {
            let lower = candidate.lowercased()
            let expected = suffix.map { lower + $0 } ?? lower
            if name == expected {
                return MatchDecision(confidence: .possible, reason: "Uygulama adı eşleşmesi", isShared: false)
            }
        }

        return nil
    }

    /// Adın başka bir kurulu uygulamayla karışmadığını ve genel bir ad olmadığını doğrular.
    private static func isUnambiguous(_ candidate: String, app: AppIdentity, otherApps: [AppIdentity]) -> Bool {
        let lower = candidate.lowercased()
        guard !genericNames.contains(lower) else { return false }
        let conflict = otherApps.contains { other in
            other.bundleIdentifier.lowercased() != app.bundleIdentifier.lowercased()
                && other.candidateNames.contains { $0.lowercased() == lower }
        }
        return !conflict
    }
}
