import SwiftUI

struct ProcessManagerView: View {
    @State private var viewModel = ProcessManagerViewModel()
    @State private var pendingAction: PendingAction?

    private enum PendingAction: Identifiable {
        case terminate
        case forceQuit

        var id: String {
            switch self {
            case .terminate: "terminate"
            case .forceQuit: "forceQuit"
            }
        }

        var isForce: Bool { self == .forceQuit }
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        VStack(alignment: .leading, spacing: 16) {
            FeatureHeader(
                title: "Process Manager",
                subtitle: "Çalışan uygulamaları ve süreçleri izleyin, sonlandırın",
                systemImage: "cpu"
            ) {
                Toggle(
                    "Sistem süreçleri",
                    isOn: Binding(
                        get: { viewModel.showSystemProcesses },
                        set: { viewModel.setShowSystemProcesses($0) }
                    )
                )
                .toggleStyle(.switch)
                .help("Açıkken macOS sistem uygulamaları ve sistem süreçleri de listelenir")
            }

            toolbar

            if viewModel.showSystemProcesses && viewModel.usedSystemTool {
                InlineNotice(
                    message: "Sistem süreçlerinin CPU ve bellek değerleri, macOS çekirdeği root olmayan uygulamalara bu veriyi vermediği için Apple'ın top aracından alınır.",
                    style: .info
                )
            }
            if viewModel.unavailableStatsCount > 0 {
                InlineNotice(
                    message: "\(viewModel.unavailableStatsCount) sürecin CPU/bellek bilgisi okunamadı.",
                    style: .warning
                )
            }

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(20)
        .task { viewModel.start() }
        .onDisappear { viewModel.stop() }
        .alert("Süreçleri sonlandır", isPresented: pendingBinding, presenting: pendingAction) { action in
            Button(action.isForce ? "Force Quit" : "Sonlandır", role: .destructive) {
                Task { await viewModel.terminateSelected(force: action.isForce) }
            }
            Button("İptal", role: .cancel) {}
        } message: { action in
            Text(confirmationMessage(for: action))
        }
        .sheet(isPresented: $viewModel.showingResults) {
            TerminationResultsView(results: viewModel.terminationResults) {
                viewModel.showingResults = false
            }
        }
    }

    private var pendingBinding: Binding<Bool> {
        Binding(
            get: { pendingAction != nil },
            set: { if !$0 { pendingAction = nil } }
        )
    }

    private func confirmationMessage(for action: PendingAction) -> String {
        let names = viewModel.terminableSelection.prefix(5).map { "\($0.name) (\($0.pid))" }.joined(separator: ", ")
        let extra = viewModel.terminableSelection.count > 5 ? " ve \(viewModel.terminableSelection.count - 5) tane daha" : ""
        var message = action.isForce
            ? "\(viewModel.terminableSelection.count) süreç kaydedilmemiş veri kaybı riskiyle zorla kapatılacak: \(names)\(extra)."
            : "\(viewModel.terminableSelection.count) süreç normal şekilde sonlandırılacak: \(names)\(extra)."
        if viewModel.protectedSelectionCount > 0 {
            message += " Seçimdeki \(viewModel.protectedSelectionCount) korumalı süreç atlanacak."
        }
        return message
    }

    // MARK: - Araç çubuğu

    private var toolbar: some View {
        @Bindable var viewModel = viewModel

        return HStack(spacing: 10) {
            SearchField(text: $viewModel.searchText, prompt: "Ad, bundle kimliği veya PID ara")

            Picker("Tür", selection: $viewModel.kindFilter) {
                ForEach(ProcessManagerViewModel.KindFilter.allCases) { filter in
                    Text(filter.title).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()

            Spacer()

            if !viewModel.selection.isEmpty {
                Text("\(viewModel.selection.count) seçili")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Button {
                pendingAction = .terminate
            } label: {
                Label("Sonlandır", systemImage: "stop.circle")
            }
            .disabled(viewModel.terminableSelection.isEmpty || viewModel.isTerminating)
            .help("Seçilen süreçleri normal şekilde sonlandır")

            Button(role: .destructive) {
                pendingAction = .forceQuit
            } label: {
                Label("Force Quit", systemImage: "xmark.octagon")
            }
            .disabled(viewModel.terminableSelection.isEmpty || viewModel.isTerminating)
            .help("Seçilen süreçleri zorla kapat")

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
                title: "Süreçler okunamadı",
                message: errorMessage
            ) {
                Task { await viewModel.refresh() }
            }
        } else if viewModel.isLoading {
            LoadingStateView(message: "Süreçler okunuyor…")
        } else if viewModel.processes.isEmpty {
            EmptyStateView(
                title: "Süreç bulunamadı",
                message: "Kullanıcıya ait çalışan bir uygulama veya süreç yok.",
                systemImage: "cpu",
                actionTitle: "Yenile"
            ) {
                Task { await viewModel.refresh() }
            }
        } else if viewModel.visibleProcesses.isEmpty {
            EmptyStateView(
                title: "Eşleşen süreç yok",
                message: "Arama veya filtre ölçütlerini değiştirin.",
                systemImage: "magnifyingglass"
            )
        } else {
            VStack(spacing: 12) {
                processTable
                if let item = viewModel.singleSelection {
                    ProcessDetailPanel(item: item)
                }
                statusBar
            }
        }
    }

    private var processTable: some View {
        @Bindable var viewModel = viewModel

        return Table(viewModel.visibleProcesses, selection: $viewModel.selection, sortOrder: $viewModel.sortOrder) {
            TableColumn("Uygulama / Süreç", value: \.name) { item in
                HStack(spacing: 8) {
                    AppIconView(
                        path: item.iconPath,
                        size: 22,
                        fallbackSystemImage: item.kind == .application ? "app.dashed" : "gearshape"
                    )
                    Text(item.name)
                        .lineLimit(1)
                    Badge(text: item.kind.title, style: item.kind == .application ? .accent : .neutral)
                    if item.isProtected {
                        Image(systemName: "lock.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help(item.protectionReason ?? "Korumalı")
                    }
                }
            }
            .width(min: 220, ideal: 300)

            TableColumn("PID", value: \.pid) { item in
                Text("\(item.pid)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .width(70)

            TableColumn("CPU", value: \.cpuSortValue) { item in
                Text(item.cpuDisplay)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(80)

            TableColumn("Bellek", value: \.memorySortValue) { item in
                Text(item.memoryDisplay)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(90)

            TableColumn("Durum", value: \.status.title) { item in
                Text(item.status.title)
                    .foregroundStyle(item.status == .running ? .primary : .secondary)
            }
            .width(100)

            TableColumn("Bundle Kimliği", value: \.bundleIdentifierDisplay) { item in
                Text(item.bundleIdentifierDisplay)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .textSelection(.enabled)
            }
            .width(min: 150, ideal: 220)
        }
        .alternatingRowBackgrounds()
        .tableStyle(.inset)
        .flexibleTable()
        .contextMenu(forSelectionType: ProcessItem.ID.self) { ids in
            let terminable = viewModel.terminableSelection
            Button("Sonlandır") { pendingAction = .terminate }
                .disabled(terminable.isEmpty)
            Button("Force Quit", role: .destructive) { pendingAction = .forceQuit }
                .disabled(terminable.isEmpty)
            Divider()
            Button("Yolu Kopyala") {
                let paths = viewModel.selectedProcesses.compactMap(\.path).joined(separator: "\n")
                guard !paths.isEmpty else { return }
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(paths, forType: .string)
            }
            .disabled(viewModel.selectedProcesses.allSatisfy { $0.path == nil })
        }
    }

    private var statusBar: some View {
        HStack(spacing: 12) {
            Text("\(viewModel.visibleProcesses.count) süreç")
            if !viewModel.processes.isEmpty {
                Text("CPU toplamı: \(Format.percentValue(viewModel.totalCPU, fractionDigits: 0))")
                Text("Bellek toplamı: \(Format.memory(viewModel.totalMemory))")
            }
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

/// Seçili tek sürecin ayrıntıları.
private struct ProcessDetailPanel: View {
    let item: ProcessItem

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                AppIconView(path: item.iconPath, size: 28, fallbackSystemImage: "gearshape")
                Text(item.name)
                    .font(.headline)
                if item.isProtected {
                    Badge(text: item.protectionReason ?? "Korumalı", style: .warning)
                }
                Spacer()
            }
            KeyValueRow(key: "PID", value: "\(item.pid) · Üst PID \(item.parentPID)")
            KeyValueRow(key: "Çalıştırılabilir dosya", value: item.path ?? "—")
            KeyValueRow(key: "Bundle kimliği", value: item.bundleIdentifierDisplay)
            KeyValueRow(key: "Kullanıcı kimliği (UID)", value: "\(item.uid)")
            KeyValueRow(key: "İstatistik kaynağı", value: item.statsSourceTitle)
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

/// Sonlandırma sonuçlarını gösteren pencere.
struct TerminationResultsView: View {
    let results: [TerminationResult]
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Sonlandırma Sonuçları")
                .font(.title3.weight(.semibold))

            List(results) { result in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: result.isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(result.isSuccess ? .green : .orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(result.name) (\(result.pid))")
                            .font(.callout.weight(.medium))
                        Text(result.message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(minHeight: 160)

            HStack {
                Spacer()
                Button("Kapat", action: close)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }
}
