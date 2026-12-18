import Foundation

/// Uygulamanın taradığı ve işlem yaptığı standart macOS konumları.
enum SystemPaths {
    /// Kullanıcının ev klasörü.
    static var home: URL { URL(fileURLWithPath: NSHomeDirectory()) }

    /// `~/Library`
    static var userLibrary: URL { home.appendingPathComponent("Library") }

    /// Kullanıcı uygulamalarının arandığı klasörler.
    static var applicationDirectories: [URL] {
        [
            URL(fileURLWithPath: "/Applications"),
            home.appendingPathComponent("Applications"),
            URL(fileURLWithPath: "/Applications/Utilities")
        ]
    }

    /// macOS ile gelen uygulamalar (kaldırma listesine girmez, yalnızca kalıntı analizinde kullanılır).
    static var systemApplicationDirectories: [URL] {
        [
            URL(fileURLWithPath: "/System/Applications"),
            URL(fileURLWithPath: "/System/Applications/Utilities")
        ]
    }

    /// Kullanıcıya özel geçici klasör (`$TMPDIR`).
    static var temporaryDirectory: URL { URL(fileURLWithPath: NSTemporaryDirectory()) }

    /// Uygulamanın kendi bundle yolu.
    static var ownBundleURL: URL { Bundle.main.bundleURL }

    /// Uygulamanın kendi bundle kimliği.
    static var ownBundleIdentifier: String { Bundle.main.bundleIdentifier ?? "com.nexora.Nexora" }
}
