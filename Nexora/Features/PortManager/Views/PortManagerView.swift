import SwiftUI

struct PortManagerView: View {
    @State private var viewModel = PortManagerViewModel()
    @State private var pendingTermination: PortEntry?

    var body: some View {
        @Bindable var viewModel = viewModel

        VStack(alignment: .leading, spacing: 16) {
            FeatureHeader(
                title: "Port Manager",
                subtitle: "Port kullanan süreçleri görüntüleyin ve yönetin",
                systemImage: "network"
            ) {
                Toggle(
                    "Otomatik güncelle",
                    isOn: Binding(
                        get: { viewModel.autoRefresh },
                        set: { viewModel.setAutoRefresh($0) }
                    )
                )
                .toggleStyle(.switch)
                .help("Liste her 5 saniyede bir yenilenir")
            }

            toolbar

            if viewModel.inaccessibleProcessCount > 0 {
                InlineNotice(
                    message: "\(viewModel.inaccessibleProcessCount) sürecin port bilgisi okunamadı. macOS, root olmayan uygulamaların başka kullanıcılara ait süreçlerin soketlerini görmesine izin vermez; bu süreçler için root yetkisi gerekir.",
                    style: .info
                )
            }

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(20)
        .task { viewModel.start() }
        .onDisappear { viewModel.stop() }
        .alert("Süreci sonlandır", isPresented: terminationBinding, presenting: pendingTermination) { entry in
            Button("Sonlandır", role: .destructive) {
                Task { await viewModel.terminateProcess(using: entry, force: false) }
            }
            Button("Force Quit", role: .destructive) {
                Task { await viewModel.terminateProcess(using: entry, force: true) }
            }
            Button("İptal", role: .cancel) {}
        } message: { entry in
            Text("\(entry.port) numaralı portu kullanan “\(entry.processName)” (PID \(entry.pid)) süreci sonlandırılacak. Port doğrudan kapatılmaz; bağlantıyı yöneten süreç kapatılır.")
        }
        .sheet(isPresented: $viewModel.showingResults) {
            TerminationResultsView(results: viewModel.terminationResults) {
                viewModel.showingResults = false
            }
        }
    }

    private var terminationBinding: Binding<Bool> {
        Binding(
            get: { pendingTermination != nil },
            set: { if !$0 { pendingTermination = nil } }
        )
    }

    // MARK: - Araç çubuğu

    private var toolbar: some View {
        @Bindable var viewModel = viewModel

        return HStack(spacing: 10) {
            SearchField(text: $viewModel.portQuery, prompt: "Port veya adres ara", width: 190)
            SearchField(text: $viewModel.processQuery, prompt: "Süreç veya uygulama ara", width: 220)

            Picker("Protokol", selection: $viewModel.protocolFilter) {
                ForEach(PortManagerViewModel.ProtocolFilter.allCases) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            Spacer()

            Button {
                Task { await viewModel.refresh() }
            } label: {
                Label("Yenile", systemImage: "arrow.clockwise")
            }
            .disabled(viewModel.isRefreshing)
        }
        .controlSize(.small)
    }

    // MARK: - İçerik

    @ViewBuilder
    private var content: some View {
        if let errorMessage = viewModel.errorMessage {
            ErrorStateView(
                title: "Portlar okunamadı",
                message: errorMessage
            ) {
                Task { await viewModel.refresh() }
            }
        } else if viewModel.isLoading {
            LoadingStateView(message: "Açık portlar taranıyor…")
        } else if viewModel.entries.isEmpty {
            EmptyStateView(
                title: "Açık port bulunamadı",
                message: "Kullanıcınıza ait süreçlerde açık bir TCP/UDP soketi yok.",
                systemImage: "network.slash",
                actionTitle: "Yenile"
            ) {
                Task { await viewModel.refresh() }
            }
        } else if viewModel.visibleEntries.isEmpty {
            EmptyStateView(
                title: "Eşleşen port yok",
                message: "Arama veya protokol filtresini değiştirin.",
                systemImage: "magnifyingglass"
            )
        } else {
            VStack(spacing: 12) {
                portTable
                if let entry = viewModel.singleSelection {
                    PortDetailPanel(entry: entry) {
                        pendingTermination = entry
                    }
                }
                statusBar
            }
        }
    }

    private var portTable: some View {
        @Bindable var viewModel = viewModel

        return Table(viewModel.visibleEntries, selection: $viewModel.selection, sortOrder: $viewModel.sortOrder) {
            TableColumn("Port", value: \.port) { entry in
                Text("\(entry.port)")
                    .monospacedDigit()
                    .fontWeight(.medium)
            }
            .width(80)

            TableColumn("Protokol", value: \.transportProtocol.rawValue) { entry in
                Badge(text: entry.transportProtocol.rawValue, style: entry.transportProtocol == .tcp ? .accent : .neutral)
            }
            .width(80)

            TableColumn("Yerel Adres", value: \.localAddress) { entry in
                Text(entry.localDisplay)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            .width(min: 150, ideal: 190)

            TableColumn("Uzak Adres", value: \.remoteDisplay) { entry in
                Text(entry.remoteDisplay)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .width(min: 150, ideal: 200)

            TableColumn("Süreç", value: \.processName) { entry in
                HStack(spacing: 6) {
                    Text(entry.processName)
                        .lineLimit(1)
                    if entry.isProtected {
                        Image(systemName: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help(entry.protectionReason ?? "Korumalı")
                    }
                }
            }
            .width(min: 140, ideal: 200)

            TableColumn("PID", value: \.pid) { entry in
                Text("\(entry.pid)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(70)

            TableColumn("Durum", value: \.state.title) { entry in
                Text(entry.state.title)
                    .foregroundStyle(entry.state == .listen || entry.state == .established ? .primary : .secondary)
            }
            .width(130)

            TableColumn("Uygulama", value: \.applicationDisplay) { entry in
                Text(entry.applicationDisplay)
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
            }
            .width(min: 140, ideal: 200)
        }
        .alternatingRowBackgrounds()
        .tableStyle(.inset)
        .flexibleTable()
        .contextMenu(forSelectionType: PortEntry.ID.self) { _ in
            if let entry = viewModel.singleSelection {
                Button("Süreci Sonlandır", role: .destructive) {
                    pendingTermination = entry
                }
                .disabled(entry.isProtected)
            }
        }
    }

    private var statusBar: some View {
        HStack(spacing: 12) {
            Text("\(viewModel.visibleEntries.count) soket")
            Text("Dinleyen: \(viewModel.listeningCount)")
            Spacer()
            if let lastUpdated = viewModel.lastUpdated {
                Text("Son güncelleme: \(Format.clockTime(lastUpdated))")
                    .monospacedDigit()
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

/// Seçili portun hangi uygulama tarafından kullanıldığını gösterir.
private struct PortDetailPanel: View {
    let entry: PortEntry
    let terminate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "app.badge.checkmark")
                    .foregroundStyle(.tint)
                Text(entry.applicationDisplay)
                    .font(.headline)
                Badge(text: entry.transportProtocol.rawValue, style: .accent)
                if entry.isProtected {
                    Badge(text: entry.protectionReason ?? "Korumalı", style: .warning)
                }
                Spacer()
                Button(role: .destructive, action: terminate) {
                    Label("Süreci Sonlandır", systemImage: "stop.circle")
                }
                .controlSize(.small)
                .disabled(entry.isProtected)
                .help(entry.isProtected ? "Bu süreç sonlandırılamaz" : "Portu kullanan süreci sonlandır")
            }
            KeyValueRow(key: "Yerel uç", value: entry.localDisplay)
            KeyValueRow(key: "Uzak uç", value: entry.remoteDisplay)
            KeyValueRow(key: "Süreç", value: "\(entry.processName) (PID \(entry.pid))")
            KeyValueRow(key: "Bundle kimliği", value: entry.bundleIdentifier ?? "—")
            KeyValueRow(key: "Çalıştırılabilir dosya", value: entry.processPath ?? "—")
            KeyValueRow(key: "Bağlantı durumu", value: entry.state.title)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 1)
        )
    }
}
