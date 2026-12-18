import Foundation
import Observation

/// App Uninstaller ekranının durumunu yönetir.
@MainActor
@Observable
final class AppUninstallerViewModel {
    var searchText = ""
    var selectedAppID: InstalledApp.ID?
    var selectedFileIDs: Set<RelatedFile.ID> = []

    private(set) var apps: [InstalledApp] = []
    private(set) var isLoading = true
    private(set) var isCalculatingSizes = false
    private(set) var errorMessage: String?
    private(set) var relatedFiles: [RelatedFile] = []
    private(set) var scannedAppID: InstalledApp.ID?
    private(set) var isScanning = false
    private(set) var isRemoving = false
    private(set) var runningBundleIDs: Set<String> = []
    private(set) var statusMessage: String?
    private(set) var statusIsError = false

    private let catalog: AppCatalog
    private let service: AppUninstalling
    private var loadGeneration = 0

    init(catalog: AppCatalog = AppCatalog(), service: AppUninstalling = AppUninstallerService()) {
        self.catalog = catalog
        self.service = service
    }

    // MARK: - Türetilmiş veriler

    var visibleApps: [InstalledApp] {
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return apps }
        return apps.filter {
            $0.name.lowercased().contains(query) || $0.bundleIdentifier.lowercased().contains(query)
        }
    }

    var selectedApp: InstalledApp? {
        guard let selectedAppID else { return nil }
        return apps.first { $0.id == selectedAppID }
    }

    var isSelectedAppRunning: Bool {
        guard let selectedApp else { return false }
        return runningBundleIDs.contains(selectedApp.bundleIdentifier.lowercased())
    }

    var hasScanResult: Bool {
        scannedAppID != nil && scannedAppID == selectedAppID
    }

    var selectedFiles: [RelatedFile] {
        relatedFiles.filter { selectedFileIDs.contains($0.id) && !$0.deletionState.isCompleted }
    }

    var totalSelectedSize: UInt64 {
        selectedFiles.reduce(0) { $0 &+ $1.size }
    }

    var failedFiles: [RelatedFile] {
        relatedFiles.filter { if case .failed = $0.deletionState { return true } else { return false } }
    }

    var pendingFiles: [RelatedFile] {
        relatedFiles.filter { !$0.deletionState.isCompleted }
    }

    var hasPendingFiles: Bool { !pendingFiles.isEmpty }

    // MARK: - Yükleme

    func loadApps() async {
        loadGeneration += 1
        let generation = loadGeneration
        let catalogResult = await catalog.userApps()
        let loaded = catalogResult.apps
        guard generation == loadGeneration else { return }
        errorMessage = catalogResult.isReadable ? nil : "Uygulama klasörleri okunamadı (/Applications erişilemez olabilir)."
        apps = loaded
        runningBundleIDs = RunningApplications.bundleIdentifiers()
        isLoading = false
        if let selectedAppID, !apps.contains(where: { $0.id == selectedAppID }) {
            self.selectedAppID = nil
        }

        isCalculatingSizes = true
        let sizes = await catalog.sizes(for: loaded)
        guard generation == loadGeneration else { return }
        apps = loaded.map { app in
            var copy = app
            copy.size = sizes[app.id] ?? 0
            return copy
        }
        isCalculatingSizes = false
    }

    func refresh() async {
        isLoading = true
        statusMessage = nil
        await loadApps()
    }

    /// Seçim değiştiğinde önceki tarama sonucunu temizler.
    func selectionChanged() {
        relatedFiles = []
        selectedFileIDs = []
        scannedAppID = nil
        statusMessage = nil
        statusIsError = false
    }

    // MARK: - Tarama

    func scanSelectedApp() async {
        guard let app = selectedApp, !isScanning else { return }
        isScanning = true
        errorMessage = nil
        statusMessage = nil
        defer { isScanning = false }

        let otherApps = await catalog.allIdentities()
        var files = await service.relatedFiles(for: app, otherApps: otherApps)

        if app.isProtected {
            files = files.map { file in
                var copy = file
                copy.deletionState = .blocked("Nexora'nın kendisi kaldırılamaz")
                return copy
            }
        }

        relatedFiles = files
        scannedAppID = app.id
        // Varsayılan seçim: yalnızca kesin eşleşen ve paylaşılmayan öğeler.
        selectedFileIDs = Set(
            files
                .filter { $0.confidence == .certain && !$0.isShared && !$0.deletionState.isFailure }
                .map(\.id)
        )
        if files.count == 1, app.isProtected {
            selectedFileIDs = []
        }
    }

    // MARK: - Seçim

    func setFileSelection(_ id: RelatedFile.ID, selected: Bool) {
        guard let file = relatedFiles.first(where: { $0.id == id }) else { return }
        if case .blocked = file.deletionState { return }
        if selected {
            selectedFileIDs.insert(id)
        } else {
            selectedFileIDs.remove(id)
        }
    }

    func selectAll(_ selected: Bool) {
        if selected {
            selectedFileIDs = Set(
                relatedFiles
                    .filter { !$0.deletionState.isCompleted && !isBlocked($0) }
                    .map(\.id)
            )
        } else {
            selectedFileIDs = []
        }
    }

    func selectCertainOnly() {
        selectedFileIDs = Set(
            relatedFiles
                .filter { $0.confidence == .certain && !$0.isShared && !$0.deletionState.isCompleted && !isBlocked($0) }
                .map(\.id)
        )
    }

    private func isBlocked(_ file: RelatedFile) -> Bool {
        if case .blocked = file.deletionState { return true }
        return false
    }

    // MARK: - Kaldırma

    func removeSelected(elevated: Bool) async {
        let targets = elevated ? failedFiles : selectedFiles
        guard !targets.isEmpty, !isRemoving else { return }
        isRemoving = true
        defer { isRemoving = false }

        let updated = await service.remove(targets, elevated: elevated)
        var bundleRemoved = false
        for item in updated {
            guard let index = relatedFiles.firstIndex(where: { $0.id == item.id }) else { continue }
            relatedFiles[index] = item
            if item.deletionState.isCompleted {
                selectedFileIDs.remove(item.id)
                if item.kind == .applicationBundle { bundleRemoved = true }
            }
        }

        let succeeded = updated.filter(\.deletionState.isCompleted)
        let failed = updated.filter(\.deletionState.isFailure)
        let freed = succeeded.reduce(UInt64(0)) { $0 &+ $1.size }
        statusIsError = !failed.isEmpty
        if elevated {
            statusMessage = failed.isEmpty
                ? "\(succeeded.count) öğe yönetici yetkisiyle kalıcı olarak silindi."
                : "\(succeeded.count) öğe silindi, \(failed.count) öğe silinemedi."
        } else {
            statusMessage = failed.isEmpty
                ? "\(succeeded.count) öğe Çöp'e taşındı (\(Format.bytes(freed)))."
                : "\(succeeded.count) öğe Çöp'e taşındı (\(Format.bytes(freed))), \(failed.count) öğe taşınamadı."
        }

        if bundleRemoved {
            await loadApps()
        }
    }
}
