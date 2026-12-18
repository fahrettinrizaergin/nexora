import Foundation

/// Sistem göstergelerini örnekleyen servis için soyutlama.
protocol SystemMonitoring: Sendable {
    func sample() async -> SystemSnapshot
}

/// CPU, bellek, disk ve ağ göstergelerini yerel macOS API'leriyle okur.
///
/// Her çağrıda yalnızca bir örnekleme yapılır; oranlar önceki örnekleme ile
/// karşılaştırılarak hesaplanır. Bu sayede gereksiz yüksek frekanslı
/// yoklama yapılmaz ve hesaplamalar arka planda yürütülür.
actor SystemMonitorService: SystemMonitoring {
    private let cpuHardware = HostCPUSampler.hardwareInfo()
    private var previousCPUTicks: CPUTicks?
    private var previousNetwork: (date: Date, counters: [String: RawInterfaceCounters])?
    private var previousDiskIO: (date: Date, counters: DiskIOCounters)?
    private var volumeCache: (date: Date, volumes: [VolumeInfo])?
    private let volumeRefreshInterval: TimeInterval = 15

    init() {
        previousCPUTicks = HostCPUSampler.read()
        previousNetwork = (Date(), Dictionary(uniqueKeysWithValues: NetworkInterfaceReader.read().map { ($0.name, $0) }))
        previousDiskIO = (Date(), DiskIOReader.read())
    }

    func sample() async -> SystemSnapshot {
        let now = Date()
        return SystemSnapshot(
            timestamp: now,
            cpu: sampleCPU(),
            memory: HostMemorySampler.read() ?? .empty,
            volumes: sampleVolumes(now: now),
            diskIO: sampleDiskIO(now: now),
            network: sampleNetwork(now: now)
        )
    }

    // MARK: - CPU

    private func sampleCPU() -> CPUSnapshot {
        guard let current = HostCPUSampler.read() else { return .empty }
        defer { previousCPUTicks = current }
        guard let previous = previousCPUTicks else { return .empty }
        let usage = HostCPUSampler.usage(previous: previous, current: current)
        return CPUSnapshot(
            usage: usage.total,
            userUsage: usage.user,
            systemUsage: usage.system,
            idleUsage: usage.idle,
            logicalCores: cpuHardware.logical,
            physicalCores: cpuHardware.physical,
            modelName: cpuHardware.model
        )
    }

    // MARK: - Disk

    private func sampleVolumes(now: Date) -> [VolumeInfo] {
        if let cache = volumeCache, now.timeIntervalSince(cache.date) < volumeRefreshInterval {
            return cache.volumes
        }
        let volumes = VolumeEnumerator.volumes()
        volumeCache = (now, volumes)
        return volumes
    }

    // MARK: - Disk G/Ç

    private func sampleDiskIO(now: Date) -> DiskIOSnapshot {
        let current = DiskIOReader.read()
        let previous = previousDiskIO
        previousDiskIO = (now, current)
        let interval = previous.map { now.timeIntervalSince($0.date) } ?? 0
        return DiskIORate.snapshot(previous: interval > 0 ? previous?.counters : nil, current: current, interval: interval)
    }

    // MARK: - Ağ

    private func sampleNetwork(now: Date) -> NetworkSnapshot {
        let current = NetworkInterfaceReader.read()
        let previousCounters = previousNetwork?.counters ?? [:]
        let interval = previousNetwork.map { now.timeIntervalSince($0.date) } ?? 0
        previousNetwork = (now, Dictionary(uniqueKeysWithValues: current.map { ($0.name, $0) }))

        var interfaces: [NetworkInterface] = []
        var totalReceived: UInt64 = 0
        var totalSent: UInt64 = 0
        var receivedDelta: UInt64 = 0
        var sentDelta: UInt64 = 0

        for entry in current where entry.isUp && !entry.isLoopback {
            let previous = previousCounters[entry.name]
            let inDelta = previous.map { entry.received >= $0.received ? entry.received - $0.received : 0 } ?? 0
            let outDelta = previous.map { entry.sent >= $0.sent ? entry.sent - $0.sent : 0 } ?? 0
            totalReceived &+= entry.received
            totalSent &+= entry.sent
            receivedDelta &+= inDelta
            sentDelta &+= outDelta
            interfaces.append(
                NetworkInterface(
                    name: entry.name,
                    address: entry.address,
                    receivedBytes: entry.received,
                    sentBytes: entry.sent,
                    isUp: entry.isUp,
                    isLoopback: entry.isLoopback,
                    receivedDelta: inDelta,
                    sentDelta: outDelta
                )
            )
        }

        let active = interfaces.max { ($0.receivedDelta &+ $0.sentDelta) < ($1.receivedDelta &+ $1.sentDelta) }
        let downloadRate = interval > 0 ? UInt64(Double(receivedDelta) / interval) : 0
        let uploadRate = interval > 0 ? UInt64(Double(sentDelta) / interval) : 0

        return NetworkSnapshot(
            downloadRate: downloadRate,
            uploadRate: uploadRate,
            totalReceived: totalReceived,
            totalSent: totalSent,
            activeInterface: active,
            interfaces: interfaces.sorted { $0.name < $1.name }
        )
    }
}
