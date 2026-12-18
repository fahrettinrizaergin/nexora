import Foundation
import Observation

/// Dashboard ekranının durumunu ve yoklama döngüsünü yönetir.
@MainActor
@Observable
final class DashboardViewModel {
    private(set) var snapshot: SystemSnapshot?
    private(set) var cpuHistory: [MetricSample] = []
    private(set) var memoryHistory: [MetricSample] = []
    private(set) var downloadHistory: [MetricSample] = []
    private(set) var uploadHistory: [MetricSample] = []
    private(set) var diskReadHistory: [MetricSample] = []
    private(set) var diskWriteHistory: [MetricSample] = []
    private(set) var isLoading = true
    private(set) var isPaused = false
    private(set) var errorMessage: String?

    /// Grafikte tutulan örnek sayısı (son 60 saniye).
    let historyLength = 60

    private let service: SystemMonitoring
    private let interval: Duration = .seconds(1)
    private var pollingTask: Task<Void, Never>?

    init(service: SystemMonitoring = SystemMonitorService()) {
        self.service = service
    }

    /// Yoklama döngüsünü başlatır. Ekran görünür olduğunda çağrılır.
    func start() {
        guard pollingTask == nil else { return }
        isPaused = false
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

    /// Yoklama döngüsünü durdurur. Ekran kaybolduğunda çağrılır.
    func stop() {
        pollingTask?.cancel()
        pollingTask = nil
    }

    func togglePause() {
        if isPaused {
            start()
        } else {
            stop()
            isPaused = true
        }
    }

    /// Tek seferlik manuel yenileme.
    func refreshNow() async {
        await refresh()
    }

    private func refresh() async {
        let sample = await service.sample()
        snapshot = sample
        errorMessage = sample.memory.total > 0 ? nil : "Bellek bilgisi çekirdekten okunamadı."
        isLoading = false

        append(MetricSample(date: sample.timestamp, value: sample.cpu.usage), to: \.cpuHistory)
        append(MetricSample(date: sample.timestamp, value: sample.memory.usage), to: \.memoryHistory)
        append(MetricSample(date: sample.timestamp, value: Double(sample.network.downloadRate)), to: \.downloadHistory)
        append(MetricSample(date: sample.timestamp, value: Double(sample.network.uploadRate)), to: \.uploadHistory)
        append(MetricSample(date: sample.timestamp, value: Double(sample.diskIO.readRate)), to: \.diskReadHistory)
        append(MetricSample(date: sample.timestamp, value: Double(sample.diskIO.writeRate)), to: \.diskWriteHistory)
    }

    private func append(_ sample: MetricSample, to keyPath: ReferenceWritableKeyPath<DashboardViewModel, [MetricSample]>) {
        var history = self[keyPath: keyPath]
        history.append(sample)
        if history.count > historyLength {
            history.removeFirst(history.count - historyLength)
        }
        self[keyPath: keyPath] = history
    }
}
