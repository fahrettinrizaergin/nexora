import Foundation
import Observation

/// System Cleaner ekranının durumunu yönetir.
@MainActor
@Observable
final class SystemCleanerViewModel {
    var selectedCategory: CleanerCategory?
    var selectedItemIDs: Set<CleanableItem.ID> = []
    /// Öğe adı, yol ve kategori üzerinde arama metni.
    var searchText = ""

    private(set) var results: [CleanerCategory: CategoryScanResult] = [:]
    private(set) var isScanning = false
    private(set) var scanningCategory: CleanerCategory?
    /// Süren kategorinin ilerlemesi (taranan / toplam aday).
    private(set) var scannedItemCount = 0
    private(set) var totalItemCount = 0
    private(set) var hasScanned = false
    private(set) var isCleaning = false
    private(set) var cleanResults: [CleanResult] = []
    var showingResults = false
    private(set) var statusMessage: String?
    private(set) var statusIsError = false

    private let service: SystemCleaning
    private let catalog: AppCatalog
    private let openFiles: OpenFileRegistry

    init(
        service: SystemCleaning = SystemCleanerService(),
        catalog: AppCatalog = AppCatalog(),
        openFiles: OpenFileRegistry = OpenFileRegistry()
    ) {
        self.service = service
        self.catalog = catalog
        self.openFiles = openFiles
    }

    // MARK: - Türetilmiş veriler

    var allItems: [CleanableItem] {
        CleanerCategory.allCases.flatMap { results[$0]?.items ?? [] }
    }

    var visibleItems: [CleanableItem] {
        let categoryItems = selectedCategory.map { results[$0]?.items ?? [] } ?? allItems
        return categoryItems
            .filter { Self.matches($0, query: searchText) }
            .sorted { $0.size > $1.size }
    }

    /// Arama metni boş değilse öğenin adı, yolu veya kategorisi eşleşmeli.
    nonisolated static func matches(_ item: CleanableItem, query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        return item.name.localizedCaseInsensitiveContains(query)
            || item.url.path.localizedCaseInsensitiveContains(query)
            || item.category.title.localizedCaseInsensitiveContains(query)
    }

    var totalSize: UInt64 {
        allItems.reduce(0) { $0 &+ $1.size }
    }

    var visibleSize: UInt64 {
        visibleItems.reduce(0) { $0 &+ $1.size }
    }

    var hasSearchQuery: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var selectedItems: [CleanableItem] {
        allItems.filter { selectedItemIDs.contains($0.id) }
    }

    var selectedSize: UInt64 {
        selectedItems.reduce(0) { $0 &+ $1.size }
    }

    var issues: [String] {
        CleanerCategory.allCases.flatMap { results[$0]?.issues ?? [] }
    }

    func result(for category: CleanerCategory) -> CategoryScanResult? {
        results[category]
    }

    // MARK: - Tarama

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        hasScanned = false
        results = [:]
        selectedItemIDs = []
        statusMessage = nil
        defer {
            isScanning = false
            scanningCategory = nil
        }

        let identities = await catalog.allIdentities()
        let context = CleanerScanContext(
            installedBundleIDs: Set(identities.map { $0.bundleIdentifier.lowercased() }),
            installedVendorPrefixes: Set(identities.compactMap(\.vendorPrefix)),
            runningBundleIDs: RunningApplications.bundleIdentifiers(),
            runningAppNames: RunningApplications.names(),
            inUsePaths: await openFiles.inUsePaths(),
            now: Date()
        )

        for category in CleanerCategory.allCases {
            scanningCategory = category
            scannedItemCount = 0
            totalItemCount = 0
            for await event in await service.scan(category: category, context: context) {
                switch event {
                case let .progress(scanned, total):
                    scannedItemCount = scanned
                    totalItemCount = total
                case let .finished(result):
                    results[category] = result
                    selectedItemIDs.formUnion(
                        result.items
                            .filter { $0.isSelectable && !$0.isSystemRelated }
                            .map(\.id)
                    )
                }
            }
        }
        hasScanned = true
    }

    // MARK: - Seçim

    func setSelection(_ id: CleanableItem.ID, selected: Bool) {
        guard let item = allItems.first(where: { $0.id == id }), item.isSelectable else { return }
        if selected {
            selectedItemIDs.insert(id)
        } else {
            selectedItemIDs.remove(id)
        }
    }

    func selectAll(_ selected: Bool) {
        if selected {
            // Görünür öğeler mevcut seçime eklenir; arama veya kategori
            // filtresi dışındaki seçimler korunur.
            selectedItemIDs.formUnion(
                visibleItems
                    .filter { $0.isSelectable && !$0.isSystemRelated }
                    .map(\.id)
            )
        } else {
            selectedItemIDs = selectedItemIDs.subtracting(visibleItems.map(\.id))
        }
    }

    // MARK: - Temizleme

    func cleanSelected() async {
        let targets = selectedItems
        guard !targets.isEmpty, !isCleaning else { return }
        isCleaning = true
        defer { isCleaning = false }

        let outcomes = await service.clean(items: targets)
        cleanResults = outcomes

        let succeeded = outcomes.filter { $0.outcome.isSuccess }
        let failed = outcomes.filter { !$0.outcome.isSuccess }
        let removedIDs = Set(succeeded.map(\.item.id))
        let freed = succeeded.reduce(UInt64(0)) { $0 &+ $1.item.size }

        for category in CleanerCategory.allCases {
            guard var result = results[category] else { continue }
            result.items.removeAll { removedIDs.contains($0.id) }
            results[category] = result
        }
        selectedItemIDs = selectedItemIDs.subtracting(removedIDs)

        statusIsError = !failed.isEmpty
        statusMessage = failed.isEmpty
            ? "\(succeeded.count) öğe Çöp'e taşındı (\(Format.bytes(freed)))."
            : "\(succeeded.count) öğe Çöp'e taşındı (\(Format.bytes(freed))), \(failed.count) öğe temizlenemedi."
        showingResults = !failed.isEmpty
    }
}
