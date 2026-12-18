import AppKit
import SwiftUI

/// Menü çubuğu simgesine tıklanınca açılan panel.
struct MenuBarPanelView: View {
    @Bindable var viewModel: MenuBarPanelViewModel
    @Environment(\.openWindow) private var openWindow

    private var tabs: [IconTab<MenuBarPanelViewModel.PanelTab>] {
        MenuBarPanelViewModel.PanelTab.allCases.map {
            IconTab(value: $0, title: $0.title, systemImage: $0.systemImage)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            IconTabBar(tabs: tabs, selection: $viewModel.selectedTab, showsTitle: false)

            Group {
                if let snapshot = viewModel.snapshot {
                    content(snapshot)
                } else {
                    LoadingStateView(message: "Sistem verileri okunuyor…")
                }
            }
            .frame(maxWidth: .infinity, minHeight: 320, alignment: .top)

            Divider()

            HStack(spacing: 8) {
                Button {
                    openMainWindow()
                } label: {
                    Label("Nexora'yı Aç", systemImage: "macwindow")
                }
                Spacer()
                Text(viewModel.isRunning ? "Canlı" : "Duraklatıldı")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Label("Çık", systemImage: "power")
                }
            }
            .controlSize(.small)
        }
        .padding(14)
        .frame(width: 380)
    }

    // MARK: - Sekme içeriği

    @ViewBuilder
    private func content(_ snapshot: SystemSnapshot) -> some View {
        switch viewModel.selectedTab {
        case .cpu:
            cpuSection(snapshot.cpu)
        case .memory:
            memorySection(snapshot.memory)
        case .disk:
            diskSection(snapshot.volumes, io: snapshot.diskIO)
        case .network:
            networkSection(snapshot.network)
        case .processes:
            processSection
        }
    }

    // MARK: - CPU

    private func cpuSection(_ cpu: CPUSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(title: "CPU", value: Format.percent(cpu.usage))
            TimeSeriesChart(
                series: [ChartSeries(id: "cpu", name: "CPU", color: .blue, samples: viewModel.cpuHistory)],
                yDomain: 0...1,
                height: 120,
                xAxisLabelCount: 1
            )
            VStack(spacing: 5) {
                KeyValueRow(key: "Kullanıcı süreçleri", value: Format.percent(cpu.userUsage))
                KeyValueRow(key: "Sistem süreçleri", value: Format.percent(cpu.systemUsage))
                KeyValueRow(key: "Çekirdekler", value: "\(cpu.logicalCores) mantıksal · \(cpu.physicalCores) fiziksel")
                KeyValueRow(key: "İşlemci", value: cpu.modelName)
            }
        }
    }

    // MARK: - Bellek

    private func memorySection(_ memory: MemorySnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(title: "Bellek", value: Format.percent(memory.usage))
            TimeSeriesChart(
                series: [ChartSeries(id: "memory", name: "Bellek", color: .purple, samples: viewModel.memoryHistory)],
                yDomain: 0...1,
                height: 120,
                xAxisLabelCount: 1
            )
            VStack(spacing: 5) {
                KeyValueRow(key: "Kullanılan", value: Format.memory(memory.used))
                KeyValueRow(key: "Boş", value: Format.memory(memory.free))
                KeyValueRow(key: "Kullanılabilir", value: Format.memory(memory.available))
                KeyValueRow(key: "Toplam", value: Format.memory(memory.total))
                KeyValueRow(
                    key: "Bellek baskısı",
                    value: memory.pressure.title,
                    valueColor: memory.pressure == .normal ? .primary : .orange
                )
            }
        }
    }

    // MARK: - Disk

    private func diskSection(_ volumes: [VolumeInfo], io: DiskIOSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader(
                title: "Disk",
                value: volumes.first.map { Format.percent($0.usage) } ?? "—"
            )
            if volumes.isEmpty {
                Text("Bağlı disk bulunamadı.")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(volumes) { volume in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Image(systemName: volume.isRemovable ? "externaldrive" : "internaldrive")
                                .foregroundStyle(.secondary)
                            Text(volume.name)
                                .font(.callout.weight(.medium))
                            Spacer()
                            Text("\(Format.bytes(volume.used)) / \(Format.bytes(volume.total))")
                                .font(.callout)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        UsageBar(value: volume.usage, tint: volume.usage > 0.9 ? .red : .orange)
                        Text("Boş: \(Format.bytes(volume.available)) · \(volume.mountPath)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Divider()

            HStack(spacing: 20) {
                rateLabel(title: "Okuma", rate: io.readRate, systemImage: "arrow.down.circle", color: .orange)
                rateLabel(title: "Yazma", rate: io.writeRate, systemImage: "arrow.up.circle", color: .teal)
            }
            TimeSeriesChart(
                series: [
                    ChartSeries(id: "read", name: "Okuma", color: .orange, samples: viewModel.diskReadHistory),
                    ChartSeries(id: "write", name: "Yazma", color: .teal, samples: viewModel.diskWriteHistory)
                ],
                height: 100,
                xAxisLabelCount: 1,
                valueLabel: { Format.rate(UInt64(max(0, $0))) }
            )
            VStack(spacing: 5) {
                KeyValueRow(key: "Toplam okunan", value: Format.bytes(io.totalRead))
                KeyValueRow(key: "Toplam yazılan", value: Format.bytes(io.totalWritten))
            }
        }
    }

    // MARK: - Ağ

    private func networkSection(_ network: NetworkSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 20) {
                rateLabel(title: "İndirme", rate: network.downloadRate, systemImage: "arrow.down", color: .blue)
                rateLabel(title: "Yükleme", rate: network.uploadRate, systemImage: "arrow.up", color: .green)
            }
            TimeSeriesChart(
                series: [
                    ChartSeries(id: "download", name: "İndirme", color: .blue, samples: viewModel.downloadHistory),
                    ChartSeries(id: "upload", name: "Yükleme", color: .green, samples: viewModel.uploadHistory)
                ],
                height: 120,
                xAxisLabelCount: 1,
                valueLabel: { Format.rate(UInt64(max(0, $0))) }
            )
            VStack(spacing: 5) {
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

    // MARK: - Süreçler

    private var processSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("En çok CPU kullananlar")
                    .font(.headline)
                Spacer()
                Text("CPU")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 52, alignment: .trailing)
                Text("Bellek")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 70, alignment: .trailing)
            }
            if viewModel.topProcesses.isEmpty {
                Text("Kullanıcıya ait süreç bulunamadı.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(viewModel.topProcesses) { process in
                    HStack(spacing: 8) {
                        AppIconView(
                            path: process.iconPath,
                            size: 18,
                            fallbackSystemImage: process.kind == .application ? "app.dashed" : "gearshape"
                        )
                        Text(process.name)
                            .lineLimit(1)
                        Spacer(minLength: 6)
                        Text(process.cpuDisplay)
                            .monospacedDigit()
                            .frame(width: 52, alignment: .trailing)
                        Text(process.memoryDisplay)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 70, alignment: .trailing)
                    }
                    .font(.callout)
                }
            }
        }
    }

    // MARK: - Yardımcılar

    private func sectionHeader(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.headline)
            Spacer()
            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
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

    private func openMainWindow() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
