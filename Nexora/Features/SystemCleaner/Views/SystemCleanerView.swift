import SwiftUI

struct SystemCleanerView: View {
    @State private var viewModel: SystemCleanerViewModel
    @State private var showingConfirmation = false

    init(viewModel: SystemCleanerViewModel = SystemCleanerViewModel()) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            FeatureHeader(
                title: "System Cleaner",
                subtitle: "Gereksiz dosyaları analiz edin ve güvenle temizleyin",
                systemImage: "sparkles"
            ) {
                Button {
                    Task { await viewModel.scan() }
                } label: {
                    Label(viewModel.hasScanned ? "Yeniden Tara" : "Sistemi Tara", systemImage: "magnifyingglass")
                }
                .disabled(viewModel.isScanning || viewModel.isCleaning)
            }

            if let statusMessage = viewModel.statusMessage {
                InlineNotice(message: statusMessage, style: viewModel.statusIsError ? .warning : .success)
            }

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(20)
        .alert("Seçilen öğeler temizlensin mi?", isPresented: $showingConfirmation) {
            Button("Çöp'e Taşı", role: .destructive) {
                Task { await viewModel.cleanSelected() }
            }
            Button("İptal", role: .cancel) {}
        } message: {
            Text("\(viewModel.selectedItems.count) öğe (toplam \(Format.bytes(viewModel.selectedSize))) Çöp'e taşınacak. İşlem Çöp'ten geri alınabilir.")
        }
        .sheet(isPresented: $viewModel.showingResults) {
            CleanResultsView(results: viewModel.cleanResults) {
                viewModel.showingResults = false
            }
        }
    }

    // MARK: - İçerik

    @ViewBuilder
    private var content: some View {
        if viewModel.isScanning {
            VStack(spacing: 14) {
                if viewModel.totalItemCount > 0 {
                    ProgressView(
                        value: Double(viewModel.scannedItemCount),
                        total: Double(viewModel.totalItemCount)
                    )
                    .frame(width: 280)
                } else {
                    ProgressView()
                        .controlSize(.large)
                }
                Text(viewModel.scanningCategory.map { "\($0.title) taranıyor…" } ?? "Sistem taranıyor…")
                    .foregroundStyle(.secondary)
                if viewModel.totalItemCount > 0 {
                    Text("\(viewModel.scannedItemCount) / \(viewModel.totalItemCount) öğe")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Text("Tarama arka planda yürütülür; açık dosyalar ve sistem bileşenleri korunur.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if !viewModel.hasScanned {
            EmptyStateView(
                title: "Sistemi tarayın",
                message: "Kullanıcı önbellekleri, günlükler, eski geçici dosyalar ve uygulama kalıntıları analiz edilir.",
                systemImage: "sparkles",
                actionTitle: "Sistemi Tara"
            ) {
                Task { await viewModel.scan() }
            }
        } else {
            VStack(alignment: .leading, spacing: 14) {
                categoryCards
                summaryBar
                itemTable
                actionBar
            }
        }
    }

    // MARK: - Kategori kartları

    private var categoryCards: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(CleanerCategory.allCases) { category in
                    categoryCard(category)
                }
            }
        }
    }

    private func categoryCard(_ category: CleanerCategory) -> some View {
        let result = viewModel.result(for: category)
        let isSelected = viewModel.selectedCategory == category
        return Button {
            viewModel.selectedCategory = isSelected ? nil : category
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: category.systemImage)
                        .foregroundStyle(.tint)
                    Text(category.title)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.primary)
                    Spacer(minLength: 4)
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.tint)
                    }
                }
                Text(Format.bytes(result?.totalSize ?? 0))
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                Text("\(result?.items.count ?? 0) öğe")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .frame(width: 210, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Color(nsColor: .separatorColor).opacity(0.6), lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
        .help(category.description)
    }

    private var summaryBar: some View {
        @Bindable var viewModel = viewModel

        return HStack(spacing: 12) {
            Text("Toplam temizlenebilir: \(Format.bytes(viewModel.totalSize))")
                .font(.callout.weight(.medium))
            if viewModel.selectedCategory != nil {
                Button("Tüm Kategoriler") { viewModel.selectedCategory = nil }
                    .buttonStyle(.link)
            }
            Spacer()
            if viewModel.hasSearchQuery {
                Text("\(viewModel.visibleItems.count) öğe · \(Format.bytes(viewModel.visibleSize))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            SearchField(text: $viewModel.searchText, prompt: "Öğe adı veya yol ara", width: 260)
            Text("Seçili: \(viewModel.selectedItems.count) öğe · \(Format.bytes(viewModel.selectedSize))")
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }

    // MARK: - Tablo

    @ViewBuilder
    private var itemTable: some View {
        if viewModel.visibleItems.isEmpty {
            if viewModel.hasSearchQuery {
                EmptyStateView(
                    title: "Eşleşen öğe yok",
                    message: "Arama metnini veya kategori seçimini değiştirin.",
                    systemImage: "magnifyingglass",
                    actionTitle: "Aramayı Temizle"
                ) {
                    viewModel.searchText = ""
                }
            } else {
                EmptyStateView(
                    title: "Temizlenebilir öğe yok",
                    message: "Bu kategoride güvenle temizlenebilecek bir öğe bulunamadı.",
                    systemImage: "checkmark.seal"
                )
            }
        } else {
            Table(viewModel.visibleItems) {
                TableColumn("Seç") { item in
                    Toggle(
                        "",
                        isOn: Binding(
                            get: { viewModel.selectedItemIDs.contains(item.id) },
                            set: { viewModel.setSelection(item.id, selected: $0) }
                        )
                    )
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .disabled(!item.isSelectable)
                }
                .width(36)

                TableColumn("Öğe") { item in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name)
                            .lineLimit(1)
                        Text(item.url.deletingLastPathComponent().path)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.head)
                    }
                    .help(item.url.path)
                }
                .width(min: 220, ideal: 320)

                TableColumn("Kategori") { item in
                    Text(item.category.title)
                        .foregroundStyle(.secondary)
                }
                .width(min: 130, ideal: 160)

                TableColumn("Boyut") { item in
                    Text(Format.bytes(item.size))
                        .monospacedDigit()
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .width(90)

                TableColumn("Dosya") { item in
                    Text("\(item.fileCount)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .width(60)

                TableColumn("Son Değişiklik") { item in
                    Text(item.lastModified.map { Format.relativeTime(since: $0) } ?? "—")
                        .foregroundStyle(.secondary)
                }
                .width(110)

                TableColumn("Durum") { item in
                    HStack(spacing: 4) {
                        if item.isInUse {
                            Badge(text: "Kullanımda", style: .warning)
                        } else if item.isSystemRelated {
                            Badge(text: "macOS bileşeni", style: .neutral)
                        } else {
                            Badge(text: "Temizlenebilir", style: .success)
                        }
                    }
                    .help(item.note ?? "")
                }
                .width(140)
            }
            .alternatingRowBackgrounds()
            .tableStyle(.inset)
            .flexibleTable()
        }
    }

    private var actionBar: some View {
        HStack(spacing: 10) {
            Button("Temizlenebilirleri Seç") { viewModel.selectAll(true) }
                .disabled(viewModel.visibleItems.isEmpty)
            Button("Seçimi Kaldır") { viewModel.selectAll(false) }
                .disabled(viewModel.selectedItemIDs.isEmpty)

            Spacer()

            if !viewModel.issues.isEmpty {
                Text("\(viewModel.issues.count) konum okunamadı")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help(viewModel.issues.joined(separator: "\n"))
            }

            Button(role: .destructive) {
                showingConfirmation = true
            } label: {
                if viewModel.isCleaning {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Label("Seçilenleri Temizle", systemImage: "trash")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.selectedItems.isEmpty || viewModel.isCleaning)
        }
        .controlSize(.small)
    }
}

/// Temizlenemeyen öğelerin listesi.
struct CleanResultsView: View {
    let results: [CleanResult]
    let close: () -> Void

    private var failures: [CleanResult] {
        results.filter { !$0.outcome.isSuccess }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Temizlenemeyen Öğeler")
                .font(.title3.weight(.semibold))

            if failures.isEmpty {
                Text("Tüm öğeler başarıyla Çöp'e taşındı.")
                    .foregroundStyle(.secondary)
            } else {
                List(failures) { result in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(result.item.name)
                                .font(.callout.weight(.medium))
                            Text(result.item.url.path)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                            Text(result.outcome.message)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(minHeight: 180)
            }

            HStack {
                Spacer()
                Button("Kapat", action: close)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}
