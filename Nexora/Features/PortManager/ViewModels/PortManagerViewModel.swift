import Foundation
import Observation

/// Port Manager ekranının durumunu yönetir.
@MainActor
@Observable
final class PortManagerViewModel {
    enum ProtocolFilter: String, CaseIterable, Identifiable {
        case all
        case tcp
        case udp

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: "Tümü"
            case .tcp: "TCP"
            case .udp: "UDP"
            }
        }
    }

    var portQuery = ""
    var processQuery = ""
    var protocolFilter: ProtocolFilter = .all
    var sortOrder: [KeyPathComparator<PortEntry>] = [KeyPathComparator(\.port, order: .forward)]
    var selection: Set<PortEntry.ID> = []

    private(set) var autoRefresh = true
    private(set) var entries: [PortEntry] = []
    private(set) var isLoading = true
    private(set) var isRefreshing = false
    private(set) var lastUpdated: Date?
    private(set) var inaccessibleProcessCount = 0
    private(set) var errorMessage: String?
    private(set) var terminationResults: [TerminationResult] = []
    var showingResults = false

    private let service: PortProviding
    private let processService: ProcessProviding
    private var pollingTask: Task<Void, Never>?

    init(service: PortProviding = PortService(), processService: ProcessProviding = ProcessService()) {
        self.service = service
        self.processService = processService
    }

    // MARK: - Türetilmiş veriler

    var visibleEntries: [PortEntry] {
        let portText = portQuery.trimmingCharacters(in: .whitespaces).lowercased()
        let processText = processQuery.trimmingCharacters(in: .whitespaces).lowercased()

        let filtered = entries.filter { entry in
            switch protocolFilter {
            case .all: break
            case .tcp: if entry.transportProtocol != .tcp { return false }
            case .udp: if entry.transportProtocol != .udp { return false }
            }
            if !portText.isEmpty {
                let matchesPort = String(entry.port).contains(portText)
                    || entry.localAddress.lowercased().contains(portText)
                    || entry.remoteDisplay.lowercased().contains(portText)
                if !matchesPort { return false }
            }
            if !processText.isEmpty {
                let matchesProcess = entry.processName.lowercased().contains(processText)
                    || (entry.applicationName?.lowercased().contains(processText) ?? false)
                    || (entry.bundleIdentifier?.lowercased().contains(processText) ?? false)
                if !matchesProcess { return false }
            }
            return true
        }
        return filtered.sorted(using: sortOrder)
    }

    var singleSelection: PortEntry? {
        guard selection.count == 1, let id = selection.first else { return nil }
        return entries.first { $0.id == id }
    }

    var listeningCount: Int {
        entries.filter { $0.state == .listen }.count
    }

    // MARK: - Yaşam döngüsü

    func start() {
        guard pollingTask == nil else { return }
        pollingTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.refresh()
                do {
                    try await Task.sleep(for: .seconds(5))
                } catch {
                    break
                }
            }
        }
    }

    func stop() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    func setAutoRefresh(_ enabled: Bool) {
        guard autoRefresh != enabled else { return }
        autoRefresh = enabled
        if enabled {
            start()
        } else {
            stop()
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let snapshot = await service.snapshot(runningApps: RunningApplications.snapshot())
        entries = snapshot.entries
        errorMessage = snapshot.listFailed ? "Süreç listesi çekirdekten okunamadı." : nil
        inaccessibleProcessCount = snapshot.inaccessibleProcessCount
        lastUpdated = snapshot.takenAt
        isLoading = false

        let alive = Set(entries.map(\.id))
        selection = selection.intersection(alive)
    }

    // MARK: - Sonlandırma

    /// Seçili portu kullanan süreci sonlandırır. Port doğrudan kapatılmaz;
    /// bağlantıyı yöneten süreç üzerinden işlem yapılır.
    func terminateProcess(using entry: PortEntry, force: Bool) async {
        let results = await processService.terminate(pids: [entry.pid], force: force)
        terminationResults = results
        showingResults = !results.isEmpty
        await refresh()
    }
}
