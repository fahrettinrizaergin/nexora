import Foundation

protocol AppUninstalling: Sendable {
    /// Uygulamanın kendisi ve ilişkili dosyalarını bulur.
    func relatedFiles(for app: InstalledApp, otherApps: [AppIdentity]) async -> [RelatedFile]
    /// Verilen öğeleri siler ve güncel durumlarını döndürür.
    func remove(_ files: [RelatedFile], elevated: Bool) async -> [RelatedFile]
}

/// İlişkili dosyaları tarar ve Çöp'e taşır.
actor AppUninstallerService: AppUninstalling {
    private let fileManager = FileManager.default

    func relatedFiles(for app: InstalledApp, otherApps: [AppIdentity]) async -> [RelatedFile] {
        let identity = AppIdentity(app)
        let bundleSize = app.size > 0 ? app.size : FileSizeCalculator.size(of: app.bundleURL).bytes
        var results: [RelatedFile] = [
            RelatedFile(
                url: app.bundleURL,
                size: bundleSize,
                kind: .applicationBundle,
                confidence: .certain,
                reason: "Uygulama paketi",
                isShared: false,
                isDirectory: true
            )
        ]

        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey]
        for location in RelatedFileMatcher.locations() {
            guard let children = try? fileManager.contentsOfDirectory(
                at: location.url,
                includingPropertiesForKeys: keys,
                options: []
            ) else { continue }

            for child in children {
                guard let decision = RelatedFileMatcher.match(
                    entryName: child.lastPathComponent,
                    location: location,
                    app: identity,
                    otherApps: otherApps
                ) else { continue }

                guard let values = try? child.resourceValues(forKeys: Set(keys)) else { continue }
                if values.isSymbolicLink == true { continue }

                let size = FileSizeCalculator.size(of: child)
                results.append(
                    RelatedFile(
                        url: child,
                        size: size.bytes,
                        kind: location.kind.relatedFileKind,
                        confidence: decision.confidence,
                        reason: decision.reason,
                        isShared: decision.isShared,
                        isDirectory: values.isDirectory ?? false
                    )
                )
            }
        }

        return results.sorted { lhs, rhs in
            if lhs.kind == .applicationBundle { return true }
            if rhs.kind == .applicationBundle { return false }
            if lhs.confidence != rhs.confidence { return lhs.confidence > rhs.confidence }
            return lhs.url.path.localizedStandardCompare(rhs.url.path) == .orderedAscending
        }
    }

    func remove(_ files: [RelatedFile], elevated: Bool) async -> [RelatedFile] {
        let roots = RelatedFileMatcher.deletionRoots()
        var updated: [RelatedFile] = []
        var privilegedTargets: [RelatedFile] = []

        for file in files {
            var item = file
            switch PathGuard.validateForDeletion(file.url, allowedRoots: roots) {
            case let .failure(error):
                item.deletionState = .blocked(error.localizedDescription)
            case .success:
                if elevated {
                    privilegedTargets.append(item)
                } else {
                    do {
                        try fileManager.trashItem(at: file.url, resultingItemURL: nil)
                        item.deletionState = .trashed
                    } catch {
                        item.deletionState = .failed(Self.message(for: error))
                    }
                }
            }
            updated.append(item)
        }

        guard !privilegedTargets.isEmpty else { return updated }

        let script = "rm -rf -- " + privilegedTargets
            .map { PrivilegedCommandRunner.shellQuote($0.url.path) }
            .joined(separator: " ")
        var failureMessage: String?
        do {
            _ = try await PrivilegedCommandRunner.shared.run(script: script)
        } catch {
            failureMessage = error.localizedDescription
        }

        for target in privilegedTargets {
            guard let index = updated.firstIndex(where: { $0.id == target.id }) else { continue }
            if !fileManager.fileExists(atPath: target.url.path) {
                updated[index].deletionState = .deletedPrivileged
            } else {
                updated[index].deletionState = .failed(failureMessage ?? "Dosya silinemedi.")
            }
        }
        return updated
    }

    private static func message(for error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain, nsError.code == NSFileWriteNoPermissionError {
            return "Yetki yetersiz (yönetici yetkisi gerekir)."
        }
        return nsError.localizedDescription
    }
}
