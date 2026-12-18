import Foundation

/// Tarama sırasında kullanılan, tek bir andaki sistem bağlamı.
struct CleanerScanContext: Sendable {
    var installedBundleIDs: Set<String>
    var installedVendorPrefixes: Set<String>
    var runningBundleIDs: Set<String>
    var runningAppNames: Set<String>
    /// Açık dosyalar ve onların üst klasörleri.
    var inUsePaths: Set<String>
    var now: Date
}

/// Tarama akışı olayları.
enum CategoryScanEvent: Sendable {
    case progress(scanned: Int, total: Int)
    case finished(CategoryScanResult)
}

/// Taranacak tek bir aday öğe.
struct ScanCandidate: Sendable {
    var url: URL
    var displayName: String
    var identifier: String
    var category: CleanerCategory
}

protocol SystemCleaning: Sendable {
    /// Kategoriyi arka planda tarar; ilerleme ve sonuç olaylarını akış olarak döndürür.
    func scan(category: CleanerCategory, context: CleanerScanContext) async -> AsyncStream<CategoryScanEvent>
    func clean(items: [CleanableItem]) async -> [CleanResult]
}

/// Güvenli temizlenebilir alanları tarar ve Çöp'e taşır.
///
/// Güvenlik kuralları:
/// - Yalnızca kullanıcının ev klasörü ve geçici klasörü taranır.
/// - /System, /Library/Caches gibi sistem önbellekleri hiçbir zaman taranmaz.
/// - Açık dosya içeren veya çalışan uygulamaya ait öğeler "kullanımda" işaretlenir.
/// - macOS bileşenlerine (com.apple.*) ait öğeler varsayılan olarak seçilmez.
actor SystemCleanerService: SystemCleaning {
    /// Geçici dosyalar için yaş eşiği.
    static let temporaryFileAge: TimeInterval = 7 * 24 * 60 * 60
    /// Aynı anda boyut hesaplanan öğe sayısı.
    private static let concurrentScans = 6

    private let fileManager = FileManager.default
    private let currentUID = getuid()

    // MARK: - Tarama

    func scan(category: CleanerCategory, context: CleanerScanContext) -> AsyncStream<CategoryScanEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: CategoryScanEvent.self)
        let started = Date()
        var issues: [String] = []
        var skipped = 0
        let candidates = enumerateCandidates(category: category, context: context, skipped: &skipped, issues: &issues)
        let total = candidates.count

        Task {
            var items: [CleanableItem] = []
            var scanned = 0
            continuation.yield(.progress(scanned: 0, total: total))

            await withTaskGroup(of: CleanableItem?.self) { group in
                var next = 0
                func addTask(_ candidate: ScanCandidate) {
                    group.addTask {
                        Self.makeItem(candidate: candidate, context: context)
                    }
                }
                while next < min(Self.concurrentScans, total) {
                    addTask(candidates[next])
                    next += 1
                }
                while let item = await group.next() {
                    scanned += 1
                    if let item {
                        items.append(item)
                    }
                    continuation.yield(.progress(scanned: scanned, total: total))
                    if next < total {
                        addTask(candidates[next])
                        next += 1
                    }
                }
            }

            items.sort { $0.size > $1.size }
            continuation.yield(
                .finished(
                    CategoryScanResult(
                        category: category,
                        items: items,
                        skippedCount: skipped,
                        issues: issues,
                        duration: Date().timeIntervalSince(started)
                    )
                )
            )
            continuation.finish()
        }
        return stream
    }

    // MARK: - Aday listesi

    private func enumerateCandidates(
        category: CleanerCategory,
        context: CleanerScanContext,
        skipped: inout Int,
        issues: inout [String]
    ) -> [ScanCandidate] {
        switch category {
        case .userCache:
            return children(of: SystemPaths.userLibrary.appendingPathComponent("Caches"), category: category, issues: &issues)
        case .userLogs:
            return children(of: SystemPaths.userLibrary.appendingPathComponent("Logs"), category: category, issues: &issues)
        case .appCache:
            return containerCacheCandidates(issues: &issues)
        case .tempFiles:
            return temporaryCandidates(context: context, skipped: &skipped, issues: &issues)
        case .appLeftovers:
            return leftoverCandidates(context: context, skipped: &skipped, issues: &issues)
        }
    }

    private func children(of directory: URL, category: CleanerCategory, issues: inout [String]) -> [ScanCandidate] {
        guard let entries = listChildren(of: directory, issues: &issues) else { return [] }
        return entries.map { entry in
            ScanCandidate(url: entry, displayName: entry.lastPathComponent, identifier: entry.lastPathComponent, category: category)
        }
    }

    private func containerCacheCandidates(issues: inout [String]) -> [ScanCandidate] {
        var candidates: [ScanCandidate] = []
        let containers = SystemPaths.userLibrary.appendingPathComponent("Containers")
        let groupContainers = SystemPaths.userLibrary.appendingPathComponent("Group Containers")

        for root in [containers, groupContainers] {
            guard let entries = listChildren(of: root, issues: &issues) else { continue }
            for container in entries {
                for relative in ["Data/Library/Caches", "Library/Caches"] {
                    let directory = container.appendingPathComponent(relative)
                    var isDirectory: ObjCBool = false
                    guard fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                        continue
                    }
                    candidates.append(
                        ScanCandidate(
                            url: directory,
                            displayName: "\(container.lastPathComponent) önbelleği",
                            identifier: container.lastPathComponent,
                            category: .appCache
                        )
                    )
                }
            }
        }
        return candidates
    }

    private func temporaryCandidates(
        context: CleanerScanContext,
        skipped: inout Int,
        issues: inout [String]
    ) -> [ScanCandidate] {
        let cutoff = context.now.addingTimeInterval(-Self.temporaryFileAge)
        var roots = [SystemPaths.temporaryDirectory]
        let containers = SystemPaths.userLibrary.appendingPathComponent("Containers")
        if let entries = listChildren(of: containers, issues: &issues) {
            roots.append(contentsOf: entries.map { $0.appendingPathComponent("Data/tmp") })
        }

        var candidates: [ScanCandidate] = []
        for root in roots {
            guard let entries = listChildren(of: root, issues: &issues) else { continue }
            for entry in entries {
                let values = try? entry.resourceValues(forKeys: [.contentModificationDateKey, .isSymbolicLinkKey])
                guard values?.isSymbolicLink != true, let modified = values?.contentModificationDate, modified < cutoff else {
                    skipped += 1
                    continue
                }
                candidates.append(
                    ScanCandidate(url: entry, displayName: entry.lastPathComponent, identifier: entry.lastPathComponent, category: .tempFiles)
                )
            }
        }
        return candidates
    }

    private func leftoverCandidates(
        context: CleanerScanContext,
        skipped: inout Int,
        issues: inout [String]
    ) -> [ScanCandidate] {
        let library = SystemPaths.userLibrary
        let locations: [(URL, SearchLocationKind)] = [
            (library.appendingPathComponent("Application Support"), .applicationSupport),
            (library.appendingPathComponent("Preferences"), .preferences),
            (library.appendingPathComponent("Containers"), .containers),
            (library.appendingPathComponent("Group Containers"), .groupContainers),
            (library.appendingPathComponent("Saved Application State"), .savedState),
            (library.appendingPathComponent("LaunchAgents"), .launchAgents),
            (library.appendingPathComponent("Application Scripts"), .applicationScripts),
            (library.appendingPathComponent("HTTPStorages"), .httpStorages),
            (library.appendingPathComponent("WebKit"), .webKit),
            (library.appendingPathComponent("Cookies"), .cookies)
        ]

        var candidates: [ScanCandidate] = []
        for (location, kind) in locations {
            guard let entries = listChildren(of: location, issues: &issues) else { continue }
            for entry in entries {
                guard let candidate = Self.bundleIdentifierCandidate(
                    from: entry.lastPathComponent,
                    stripsKnownSuffix: kind.fileSuffix != nil
                ) else { continue }

                let lower = candidate.lowercased()
                if lower.hasPrefix("com.apple.") { continue }
                if context.installedBundleIDs.contains(lower) { continue }
                if context.runningBundleIDs.contains(lower) { continue }
                if context.installedBundleIDs.contains(where: { lower.hasPrefix($0 + ".") }) { continue }
                if context.installedVendorPrefixes.contains(where: { lower.hasPrefix($0 + ".") || lower == $0 }) { continue }
                if !isOwnedByCurrentUser(entry) { continue }
                // Başlatma ajanının işaret ettiği program hâlâ varsa kalıntı değildir.
                if kind == .launchAgents, launchAgentProgramExists(entry) { continue }

                candidates.append(
                    ScanCandidate(url: entry, displayName: entry.lastPathComponent, identifier: candidate, category: .appLeftovers)
                )
            }
        }
        return candidates
    }

    // MARK: - Öğe üretimi

    /// Adayın boyutunu hesaplar ve temizlenebilirlik durumunu belirler.
    /// Paralel çalışabilmesi için actor dışında (nonisolated) tanımlanmıştır.
    nonisolated private static func makeItem(candidate: ScanCandidate, context: CleanerScanContext) -> CleanableItem? {
        let url = candidate.url
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .contentModificationDateKey]
        guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
        if values.isSymbolicLink == true { return nil }

        let lowerIdentifier = candidate.identifier.lowercased()
        // Uygulamanın kendi verileri temizlenmez.
        if lowerIdentifier == SystemPaths.ownBundleIdentifier.lowercased() { return nil }
        if url.path.contains(SystemPaths.ownBundleIdentifier) { return nil }

        let resolvedPath = OpenFileRegistry.normalize(url.resolvingSymlinksInPath().path)
        let size = FileSizeCalculator.size(of: url)
        guard size.bytes > 0 else { return nil }

        var inUseReason: String?
        if context.inUsePaths.contains(resolvedPath) {
            inUseReason = "Açık dosya içeriyor"
        } else if context.runningBundleIDs.contains(lowerIdentifier) {
            inUseReason = "Çalışan uygulama"
        } else if context.runningAppNames.contains(lowerIdentifier) {
            inUseReason = "Çalışan uygulama"
        }

        var note: String?
        if size.isPartial {
            note = "Bazı alt klasörler okunamadı; boyut eksik olabilir."
        }

        return CleanableItem(
            url: url,
            name: candidate.displayName,
            size: size.bytes,
            fileCount: size.fileCount,
            lastModified: values.contentModificationDate,
            category: candidate.category,
            isDirectory: values.isDirectory ?? false,
            isInUse: inUseReason != nil,
            isSystemRelated: lowerIdentifier.hasPrefix("com.apple."),
            note: inUseReason.map { "\($0). \(note ?? "")".trimmingCharacters(in: .whitespaces) } ?? note
        )
    }

    // MARK: - Yardımcılar

    private func listChildren(of directory: URL, issues: inout [String]) -> [URL]? {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return nil
        }
        do {
            return try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: []
            )
        } catch {
            issues.append("\(directory.path): \(error.localizedDescription)")
            return nil
        }
    }

    /// Başlatma ajanı plist'inin çalıştırdığı program diskte hâlâ mevcut mu?
    private func launchAgentProgramExists(_ url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return false
        }
        var candidates: [String] = []
        if let program = plist["Program"] as? String {
            candidates.append(program)
        }
        if let arguments = plist["ProgramArguments"] as? [String], let first = arguments.first {
            candidates.append(first)
        }
        return candidates.contains { fileManager.fileExists(atPath: $0) }
    }

    private func isOwnedByCurrentUser(_ url: URL) -> Bool {
        guard let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let owner = attributes[.ownerAccountID] as? NSNumber else { return false }
        return owner.uint32Value == currentUID
    }

    /// Dosya adı bir bundle kimliği biçimindeyse kimliği döndürür.
    static func bundleIdentifierCandidate(from name: String, stripsKnownSuffix: Bool) -> String? {
        var candidate = name
        if candidate.hasPrefix("group.") {
            candidate = String(candidate.dropFirst("group.".count))
        }
        if stripsKnownSuffix {
            for suffix in [".plist", ".savedstate", ".binarycookies"] where candidate.hasSuffix(suffix) {
                candidate = String(candidate.dropLast(suffix.count))
                break
            }
        }
        let components = candidate.split(separator: ".", omittingEmptySubsequences: false)
        guard components.count >= 3 else { return nil }
        guard let first = components.first, first.first?.isLetter == true else { return nil }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        for component in components {
            guard !component.isEmpty,
                  component.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        }
        return candidate
    }

    // MARK: - Temizleme

    func clean(items: [CleanableItem]) async -> [CleanResult] {
        let roots = [SystemPaths.userLibrary, SystemPaths.temporaryDirectory]
        var results: [CleanResult] = []

        for item in items {
            if item.isInUse {
                results.append(CleanResult(item: item, outcome: .skipped("Kullanımda olduğu için atlandı.")))
                continue
            }
            switch PathGuard.validateForDeletion(item.url, allowedRoots: roots) {
            case let .failure(error):
                results.append(CleanResult(item: item, outcome: .failed(error.localizedDescription)))
            case .success:
                do {
                    try fileManager.trashItem(at: item.url, resultingItemURL: nil)
                    results.append(CleanResult(item: item, outcome: .trashed))
                } catch {
                    results.append(CleanResult(item: item, outcome: .failed(error.localizedDescription)))
                }
            }
        }
        return results
    }
}
