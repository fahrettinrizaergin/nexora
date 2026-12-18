import Foundation
import Observation

/// Menü çubuğundaki açılır panelin durumunu yönetir.
@MainActor
@Observable
final class MenuBarPanelViewModel {
    /// Paneldeki simgeli sekmeler.
    enum PanelTab: String, CaseIterable, Hashable {
        case cpu
        case memory
        case disk
        case network
        case processes

        var title: String {
            switch self {
            case .cpu: "CPU"
            case .memory: "Bellek"
            case .disk: "Disk"
            case .network: "Ağ"
            case .processes: "Süreçler"
            }
        }

        var systemImage: String {
            switch self {
            case .cpu: "cpu"
            case .memory: "memorychip"
            case .disk: "internaldrive"
            case .network: "network"
            case .processes: "list.bullet.rectangle"
            }
        }
    }

    var selectedTab: PanelTab = .cpu

    private(set) var snapshot: SystemSnapshot?
    private(set) var cpuHistory: [MetricSample] = []
    private(set) var memoryHistory: [MetricSample] = []
    private(set) var downloadHistory: [MetricSample] = []
    private(set) var uploadHistory: [MetricSample] = []
    private(set) var diskReadHistory: [MetricSample] = []
    private(set) var diskWriteHistory: [MetricSample] = []
    private(set) var topProcesses: [ProcessItem] = []
    private(set) var isLoading = true
    private(set) var isRunning = false

    /// Grafikte tutulan örnek sayısı.
    let historyLength = 60
    /// Panelde gösterilen süreç sayısı.
    let processLimit = 8

    private let monitor: SystemMonitoring
    private let processService: ProcessProviding
    private let interval: Duration = .seconds(2)
    private var pollingTask: Task<Void, Never>?
    private var tick = 0
    private var hasWarmProcessSample = false

    init(
        monitor: SystemMonitoring = SystemMonitorService(),
        processService: ProcessProviding = ProcessService()
    ) {
        self.monitor = monitor
        self.processService = processService
    }

    /// Panel açıldığında çağrılır.
    func start() {
        guard pollingTask == nil else { return }
        isRunning = true
        pollingTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                await self.refresh()
                do {
                    try await Task.sleep(for: self.interval)
                } catch {
                    break
                }
            }
        }
    }

    /// Panel kapandığında çağrılır; yoklama durdurulur.
    func stop() {
        pollingTask?.cancel()
        pollingTask = nil
        isRunning = false
    }

    private func refresh() async {
        let sample = await monitor.sample()
        snapshot = sample
        isLoading = false

        append(MetricSample(date: sample.timestamp, value: sample.cpu.usage), to: \.cpuHistory)
        append(MetricSample(date: sample.timestamp, value: sample.memory.usage), to: \.memoryHistory)
        append(MetricSample(date: sample.timestamp, value: Double(sample.network.downloadRate)), to: \.downloadHistory)
        append(MetricSample(date: sample.timestamp, value: Double(sample.network.uploadRate)), to: \.uploadHistory)
        append(MetricSample(date: sample.timestamp, value: Double(sample.diskIO.readRate)), to: \.diskReadHistory)
        append(MetricSample(date: sample.timestamp, value: Double(sample.diskIO.writeRate)), to: \.diskWriteHistory)

        tick += 1
        // Süreç listesi her iki örneklemede bir (yaklaşık 4 saniye) yenilenir.
        if tick % 2 == 0 || topProcesses.isEmpty {
            await refreshProcesses()
        }
    }

    private func refreshProcesses() async {
        let runningApps = RunningApplications.snapshot()
        if !hasWarmProcessSample {
            // İlk örnekte CPU yüzdesi hesaplanabilmesi için kısa bir ön ısıtma.
            _ = await processService.snapshot(includeSystem: false, runningApps: runningApps)
            try? await Task.sleep(for: .milliseconds(350))
            hasWarmProcessSample = true
        }
        let processSnapshot = await processService.snapshot(includeSystem: false, runningApps: runningApps)
        topProcesses = Array(
            processSnapshot.processes
                .sorted { $0.cpuSortValue > $1.cpuSortValue }
                .prefix(processLimit)
        )
    }

    private func append(_ sample: MetricSample, to keyPath: ReferenceWritableKeyPath<MenuBarPanelViewModel, [MetricSample]>) {
        var history = self[keyPath: keyPath]
        history.append(sample)
        if history.count > historyLength {
            history.removeFirst(history.count - historyLength)
        }
        self[keyPath: keyPath] = history
    }
}
