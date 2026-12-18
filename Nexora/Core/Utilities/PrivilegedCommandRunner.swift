import Foundation

/// Yönetici yetkisi gerektiren işlemleri macOS'un standart yetkilendirme
/// mekanizmasıyla (`osascript … with administrator privileges`) çalıştırır.
///
/// Parola istemi macOS tarafından gösterilir; uygulama parolayı hiçbir zaman
/// görmez veya saklamaz.
actor PrivilegedCommandRunner {
    static let shared = PrivilegedCommandRunner()

    /// Kabuk komut dosyasını yönetici yetkisiyle çalıştırır ve standart çıktıyı döndürür.
    func run(script: String) async throws -> String {
        let directory = try makeScriptDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let scriptURL = directory.appendingPathComponent("command.sh")
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)

        let appleScript = """
        do shell script "/bin/sh " & quoted form of "\(scriptURL.path)" with administrator privileges
        """
        return try await runOsascript(appleScript)
    }

    /// Bir yolu kabuk komut dosyasında güvenle kullanılabilecek biçime çevirir.
    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func makeScriptDirectory() throws -> URL {
        let base = URL(fileURLWithPath: NSTemporaryDirectory())
        let directory = try FileManager.default.url(
            for: .itemReplacementDirectory,
            in: .userDomainMask,
            appropriateFor: base,
            create: true
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        return directory
    }

    private func runOsascript(_ appleScript: String) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", appleScript]
            let output = ProcessOutputBox()
            process.standardOutput = output.standardOutput
            process.standardError = output.standardError
            process.terminationHandler = { process in
                let data = output.readAll()
                let standardOutput = String(decoding: data.standardOutput, as: UTF8.self)
                let standardError = String(decoding: data.standardError, as: UTF8.self)
                if process.terminationStatus == 0 {
                    continuation.resume(returning: standardOutput)
                } else if standardError.contains("User canceled") || standardError.contains("-128") {
                    continuation.resume(throwing: NexoraError.cancelled)
                } else {
                    let detail = standardError.isEmpty ? "osascript çıkış kodu \(process.terminationStatus)" : standardError
                    continuation.resume(throwing: NexoraError.helperFailed(detail: detail.trimmingCharacters(in: .whitespacesAndNewlines)))
                }
            }
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: NexoraError.helperFailed(detail: error.localizedDescription))
            }
        }
    }
}

/// `Process` çıktı borularını `@Sendable` kapanışlarda kullanılabilir kılan kutu.
private final class ProcessOutputBox: @unchecked Sendable {
    let standardOutput = Pipe()
    let standardError = Pipe()

    func readAll() -> (standardOutput: Data, standardError: Data) {
        (
            standardOutput.fileHandleForReading.readDataToEndOfFile(),
            standardError.fileHandleForReading.readDataToEndOfFile()
        )
    }
}
