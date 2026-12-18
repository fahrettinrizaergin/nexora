import SwiftUI

struct DashboardView: View {
    @State private var viewModel = DashboardViewModel()

    /// Kartlar her genişlikte dengeli görünsün diye iki sütunlu ızgara.
    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                FeatureHeader(
                    title: "Dashboard",
                    subtitle: "CPU, bellek, disk ve ağ kullanımının canlı görünümü",
                    systemImage: "gauge.with.dots.needle.50percent"
                ) {
                    headerControls
                }

                if let errorMessage = viewModel.errorMessage {
                    InlineNotice(message: errorMessage, style: .error)
                }

                if let snapshot = viewModel.snapshot {
                    LazyVGrid(columns: columns, spacing: 16) {
                        cpuCard(snapshot.cpu)
                            .frame(maxHeight: .infinity)
                        memoryCard(snapshot.memory)
                            .frame(maxHeight: .infinity)
                        diskCard(snapshot.volumes, io: snapshot.diskIO)
                            .frame(maxHeight: .infinity)
                        networkCard(snapshot.network)
                            .frame(maxHeight: .infinity)
                    }
                } else {
                    LoadingStateView(message: "Sistem verileri okunuyor…")
                        .frame(minHeight: 320)
                }
            }
            .padding(20)
        }
        .task { viewModel.start() }
        .onDisappear { viewModel.stop() }
    }

    // MARK: - Başlık

    private var headerControls: some View {
        HStack(spacing: 10) {
            if let timestamp = viewModel.snapshot?.timestamp {
                Text("Son güncelleme: \(Format.clockTime(timestamp))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Button {
                viewModel.togglePause()
            } label: {
                Label(
                    viewModel.isPaused ? "Sürdür" : "Duraklat",
                    systemImage: viewModel.isPaused ? "play.fill" : "pause.fill"
                )
            }
            .help(viewModel.isPaused ? "Canlı güncellemeyi sürdür" : "Canlı güncellemeyi duraklat")

            Button {
                Task { await viewModel.refreshNow() }
            } label: {
                Label("Yenile", systemImage: "arrow.clockwise")
            }
            .help("Şimdi yenile")
        }
        .controlSize(.small)
    }

    // MARK: - CPU

    private func cpuCard(_ cpu: CPUSnapshot) -> some View {
        CardView(
            title: "CPU",
            systemImage: "cpu",
            accessory: AnyView(
                Text(Format.percent(cpu.usage))
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
            )
        ) {
            TimeSeriesChart(
                series: [ChartSeries(id: "cpu", name: "CPU", color: .blue, samples: viewModel.cpuHistory)],
                yDomain: 0...1
            )
            chartCaption

            VStack(spacing: 6) {
                KeyValueRow(key: "Kullanıcı süreçleri", value: Format.percent(cpu.userUsage))
                KeyValueRow(key: "Sistem süreçleri", value: Format.percent(cpu.systemUsage))
                KeyValueRow(key: "Çekirdekler", value: "\(cpu.logicalCores) mantıksal · \(cpu.physicalCores) fiziksel")
                KeyValueRow(key: "İşlemci", value: cpu.modelName)
            }
        }
    }

    // MARK: - Bellek

    private func memoryCard(_ memory: MemorySnapshot) -> some View {
        CardView(
            title: "Bellek",
            systemImage: "memorychip",
            accessory: AnyView(
                Text(Format.percent(memory.usage))
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
            )
        ) {
            TimeSeriesChart(
                series: [ChartSeries(id: "memory", name: "Bellek", color: .purple, samples: viewModel.memoryHistory)],
                yDomain: 0...1
            )
            chartCaption

            VStack(spacing: 6) {
                KeyValueRow(key: "Kullanılan", value: Format.memory(memory.used))
                KeyValueRow(key: "Boş", value: Format.memory(memory.free))
                KeyValueRow(key: "Kullanılabilir", value: Format.memory(memory.available))
                KeyValueRow(key: "Toplam", value: Format.memory(memory.total))

                DisclosureGroup("Ayrıntılar") {
                    VStack(spacing: 6) {
                        KeyValueRow(key: "Uygulama belleği", value: Format.memory(memory.appMemory))
                        KeyValueRow(key: "Wired (kilitli)", value: Format.memory(memory.wired))
                        KeyValueRow(key: "Sıkıştırılmış", value: Format.memory(memory.compressed))
                        KeyValueRow(key: "Geri kazanılabilir", value: Format.memory(memory.cached))
                        KeyValueRow(
                            key: "Takas (swap)",
                            value: memory.swapTotal > 0
                                ? "\(Format.memory(memory.swapUsed)) / \(Format.memory(memory.swapTotal))"
                                : "Kullanılmıyor"
                        )
                        KeyValueRow(
                            key: "Bellek baskısı",
                            value: memory.pressure.title,
                            valueColor: memory.pressure == .normal ? .primary : .orange
                        )
                    }
                    .padding(.top, 6)
                }
                .font(.callout)
            }
        }
    }

    // MARK: - Disk

    private func diskCard(_ volumes: [VolumeInfo], io: DiskIOSnapshot) -> some View {
        CardView(
            title: "Disk",
            systemImage: "internaldrive",
            accessory: AnyView(
                Text(volumes.first.map { Format.percent($0.usage) } ?? "—")
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
            )
        ) {
            if volumes.isEmpty {
                Text("Bağlı disk bulunamadı.")
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(volumes) { volume in
                        volumeRow(volume)
                    }
                }
            }

            Divider()

            HStack(spacing: 24) {
                rateLabel(title: "Okuma", rate: io.readRate, systemImage: "arrow.down.circle", color: .orange)
                rateLabel(title: "Yazma", rate: io.writeRate, systemImage: "arrow.up.circle", color: .teal)
            }

            TimeSeriesChart(
                series: [
                    ChartSeries(id: "read", name: "Okuma", color: .orange, samples: viewModel.diskReadHistory),
                    ChartSeries(id: "write", name: "Yazma", color: .teal, samples: viewModel.diskWriteHistory)
                ],
                valueLabel: { Format.rate(UInt64(max(0, $0))) }
            )
            chartCaption

            VStack(spacing: 6) {
                KeyValueRow(key: "Toplam okunan", value: Format.bytes(io.totalRead))
                KeyValueRow(key: "Toplam yazılan", value: Format.bytes(io.totalWritten))
            }
        }
    }

    private func volumeRow(_ volume: VolumeInfo) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: volume.isRemovable ? "externaldrive" : "internaldrive")
                    .foregroundStyle(.secondary)
                Text(volume.name)
                    .font(.callout.weight(.medium))
                if volume.isReadOnly {
                    Badge(text: "Salt okunur")
                }
                Spacer()
                Text("\(Format.bytes(volume.used)) / \(Format.bytes(volume.total))")
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            UsageBar(value: volume.usage, tint: volume.usage > 0.9 ? .red : .orange)
            HStack {
                Text("Boş: \(Format.bytes(volume.available))")
                Spacer()
                Text("\(volume.mountPath) · \(volume.format)")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    // MARK: - Ağ

    private func networkCard(_ network: NetworkSnapshot) -> some View {
        CardView(title: "Ağ", systemImage: "network") {
            HStack(spacing: 24) {
                rateLabel(title: "İndirme", rate: network.downloadRate, systemImage: "arrow.down", color: .blue)
                rateLabel(title: "Yükleme", rate: network.uploadRate, systemImage: "arrow.up", color: .green)
            }

            TimeSeriesChart(
                series: [
                    ChartSeries(id: "download", name: "İndirme", color: .blue, samples: viewModel.downloadHistory),
                    ChartSeries(id: "upload", name: "Yükleme", color: .green, samples: viewModel.uploadHistory)
                ],
                valueLabel: { Format.rate(UInt64(max(0, $0))) }
            )
            chartCaption

            VStack(spacing: 6) {
                KeyValueRow(
                    key: "Aktif arayüz",
                    value: network.activeInterface.map { interface in
                        interface.address.map { "\(interface.name) (\($0))" } ?? interface.name
                    } ?? "Yok"
                )
                KeyValueRow(key: "Toplam alınan", value: Format.bytes(network.totalReceived))
                KeyValueRow(key: "Toplam gönderilen", value: Format.bytes(network.totalSent))
            }
        }
    }

    private func rateLabel(title: String, rate: UInt64, systemImage: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(color)
            Text(Format.rate(rate))
                .font(.title3.weight(.semibold))
                .monospacedDigit()
        }
    }

    private var chartCaption: some View {
        Text("Son \(viewModel.historyLength) saniye")
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
