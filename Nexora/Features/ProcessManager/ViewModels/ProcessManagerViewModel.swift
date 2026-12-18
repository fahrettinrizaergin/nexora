import Foundation
import Observation

/// Process Manager ekranının durumunu yönetir.
@MainActor
@Observable
final class ProcessManagerViewModel {
    enum KindFilter: String, CaseIterable, Identifiable {
        case all
        case applications
        case processes

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: "Tümü"
            case .applications: "Uygulamalar"
            case .processes: "Süreçler"
            }
        }
    }

    var searchText = ""
    var kindFilter: KindFilter = .all
    var sortOrder: [KeyPathComparator<ProcessItem>] = [
        KeyPathComparator(\.cpuSortValue, order: .reverse)
    ]
    var selection: Set<Int32> = []

    private(set) var showSystemProcesses = false
    private(set) var processes: [ProcessItem] = []
    private(set) var isLoading = true
    private(set) var isRefreshing = false
    private(set) var lastUpdated: Date?
    private(set) var unavailableStatsCount = 0
    private(set) var usedSystemTool = false
    private(set) var errorMessage: String?
    private(set) var terminationResults: [TerminationResult] = []
    private(set) var isTerminating = false
    var showingResults = false

    private let service: ProcessProviding
    private var pollingTask: Task<Void, Never>?
    private var hasWarmSample = false

    init(service: ProcessProviding = ProcessService()) {
        self.service = service
    }

    // MARK: - Türetilmiş veriler

    var visibleProcesses: [ProcessItem] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = processes.filter { item in
            switch kindFilter {
            case .all: break
            case .applications: if item.kind != .application { return false }
            case .processes: if item.kind != .process { return false }
            }
            guard !query.isEmpty else { return true }
            if let pid = Int32(query), item.pid == pid { return true }
            return item.name.lowercased().contains(query)
                || item.command.lowercased().contains(query)
                || (item.bundleIdentifier?.lowercased().contains(query) ?? false)
                || String(item.pid).contains(query)
        }
        return filtered.sorted(using: sortOrder)
    }

    var selectedProcesses: [ProcessItem] {
        processes.filter { selection.contains($0.pid) }
    }

    var terminableSelection: [ProcessItem] {
        selectedProcesses.filter { !$0.isProtected }
    }

    var protectedSelectionCount: Int {
        selectedProcesses.count - terminableSelection.count
    }

    var singleSelection: ProcessItem? {
        guard selection.count == 1, let pid = selection.first else { return nil }
        return processes.first { $0.pid == pid }
    }

    var totalCPU: Double {
        processes.compactMap(\.cpuUsage).reduce(0, +)
    }

    var totalMemory: UInt64 {
        processes.compactMap(\.memoryBytes).reduce(0, &+)
    }

    // MARK: - Yaşam döngüsü

    func start() {
        guard pollingTask == nil else { return }
        pollingTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.refresh()
                let interval: Duration = self.showSystemProcesses ? .seconds(5) : .seconds(2)
                do {
                    try await Task.sleep(for: interval)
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

    func setShowSystemProcesses(_ enabled: Bool) {
        guard showSystemProcesses != enabled else { return }
        showSystemProcesses = enabled
        selection.removeAll()
        stop()
        start()
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        let runningApps = RunningApplications.snapshot()
        if !hasWarmSample {
            // İlk örnekte CPU yüzdesi hesaplanabilmesi için kısa bir ön ısıtma.
            _ = await service.snapshot(includeSystem: showSystemProcesses, runningApps: runningApps)
            try? await Task.sleep(for: .milliseconds(350))
            hasWarmSample = true
        }

        let snapshot = await service.snapshot(includeSystem: showSystemProcesses, runningApps: runningApps)
        processes = snapshot.processes
        errorMessage = snapshot.listFailed ? "Süreç listesi çekirdekten okunamadı." : nil
        unavailableStatsCount = snapshot.unavailableStatsCount
        usedSystemTool = snapshot.usedSystemTool
        lastUpdated = snapshot.takenAt
        isLoading = false

        let alive = Set(processes.map(\.pid))
        selection = selection.intersection(alive)
    }

    // MARK: - Sonlandırma

    func terminateSelected(force: Bool) async {
        let targets = terminableSelection
        guard !targets.isEmpty, !isTerminating else { return }
        isTerminating = true
        defer { isTerminating = false }

        let results = await service.terminate(pids: targets.map(\.pid), force: force)
        terminationResults = results
        showingResults = !results.isEmpty
        selection.removeAll()
        await refresh()
    }
}
