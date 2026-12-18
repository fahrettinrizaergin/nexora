import SwiftUI

struct AppUninstallerView: View {
    @State private var viewModel: AppUninstallerViewModel
    @State private var showingConfirmation = false

    init(viewModel: AppUninstallerViewModel = AppUninstallerViewModel()) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        @Bindable var viewModel = viewModel

        VStack(alignment: .leading, spacing: 16) {
            FeatureHeader(
                title: "App Uninstaller",
                subtitle: "Uygulamaları ilişkili dosyalarıyla birlikte kaldırın",
                systemImage: "xmark.bin"
            ) {
                SearchField(text: $viewModel.searchText, prompt: "Uygulama ara", width: 240)
                Button {
                    Task { await viewModel.refresh() }
                } label: {
                    Label("Yenile", systemImage: "arrow.clockwise")
                }
                .controlSize(.small)
                .disabled(viewModel.isLoading)
            }

            HStack(spacing: 16) {
                appList
                    .frame(width: 320)
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(20)
        .task { await viewModel.loadApps() }
        .onChange(of: viewModel.selectedAppID) { _, _ in
            viewModel.selectionChanged()
        }
        .alert("Seçilen öğeler Çöp'e taşınsın mı?", isPresented: $showingConfirmation) {
            Button("Çöp'e Taşı", role: .destructive) {
                Task { await viewModel.removeSelected(elevated: false) }
            }
            Button("İptal", role: .cancel) {}
        } message: {
            Text(confirmationMessage)
        }
    }

    private var confirmationMessage: String {
        var message = "\(viewModel.selectedFiles.count) öğe (toplam \(Format.bytes(viewModel.totalSelectedSize))) Çöp'e taşınacak. Bu işlem Çöp'ten geri alınabilir."
        if viewModel.isSelectedAppRunning {
            message += " Uygulama şu anda çalışıyor; kapatmadan kaldırmak beklenmeyen davranışlara yol açabilir."
        }
        return message
    }

    // MARK: - Uygulama listesi

    private var appList: some View {
        @Bindable var viewModel = viewModel

        return Group {
            if let errorMessage = viewModel.errorMessage {
                ErrorStateView(
                    title: "Uygulamalar okunamadı",
                    message: errorMessage
                ) {
                    Task { await viewModel.refresh() }
                }
            } else if viewModel.isLoading && viewModel.apps.isEmpty {
                LoadingStateView(message: "Uygulamalar taranıyor…")
            } else if viewModel.visibleApps.isEmpty {
                EmptyStateView(
                    title: "Uygulama bulunamadı",
                    message: viewModel.searchText.isEmpty
                        ? "/Applications klasöründe uygulama bulunamadı."
                        : "Arama ölçütüne uyan uygulama yok.",
                    systemImage: "app.dashed"
                )
            } else {
                List(viewModel.visibleApps, selection: $viewModel.selectedAppID) { app in
                    AppRow(
                        app: app,
                        sizeText: app.size > 0
                            ? Format.bytes(app.size)
                            : (viewModel.isCalculatingSizes ? "…" : "—")
                    )
                    .tag(app.id)
                    .padding(.vertical, 2)
                }
                .listStyle(.inset)
                .flexibleTable()
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 1)
        )
    }

    // MARK: - Ayrıntı

    @ViewBuilder
    private var detail: some View {
        if let app = viewModel.selectedApp {
            VStack(alignment: .leading, spacing: 14) {
                appHeader(app)

                if let statusMessage = viewModel.statusMessage {
                    InlineNotice(message: statusMessage, style: viewModel.statusIsError ? .warning : .success)
                }

                if viewModel.isScanning {
                    LoadingStateView(message: "İlişkili dosyalar taranıyor…")
                } else if viewModel.hasScanResult {
                    if viewModel.relatedFiles.isEmpty {
                        EmptyStateView(
                            title: "İlişkili dosya bulunamadı",
                            message: "Bu uygulama için bilinen konumlarda ilişkili dosya bulunamadı.",
                            systemImage: "doc.questionmark"
                        )
                    } else {
                        fileTable
                        actionBar
                    }
                } else {
                    EmptyStateView(
                        title: "İlişkili dosyaları tarayın",
                        message: "Uygulamanın kendisi ve bilinen konumlardaki ilişkili dosyaları listelenir.",
                        systemImage: "magnifyingglass",
                        actionTitle: "Tara"
                    ) {
                        Task { await viewModel.scanSelectedApp() }
                    }
                }
            }
        } else {
            EmptyStateView(
                title: "Bir uygulama seçin",
                message: "Soldaki listeden kaldırmak istediğiniz uygulamayı seçin.",
                systemImage: "sidebar.left"
            )
        }
    }

    private func appHeader(_ app: InstalledApp) -> some View {
        CardView {
            HStack(alignment: .top, spacing: 14) {
                AppIconView(path: app.bundleURL.path, size: 56)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(app.name)
                            .font(.title3.weight(.semibold))
                        if app.isProtected {
                            Badge(text: "Korumalı", style: .warning)
                        }
                        if viewModel.isSelectedAppRunning {
                            Badge(text: "Çalışıyor", style: .accent)
                        }
                    }
                    Text(app.bundleIdentifier)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Text("Sürüm \(app.version) · \(app.size > 0 ? Format.bytes(app.size) : "boyut hesaplanıyor…") · \(app.locationDisplay)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Spacer()
                Button {
                    Task { await viewModel.scanSelectedApp() }
                } label: {
                    Label(viewModel.hasScanResult ? "Yeniden Tara" : "İlişkili Dosyaları Tara", systemImage: "magnifyingglass")
                }
                .disabled(viewModel.isScanning || viewModel.isRemoving)
            }
        }
    }

    // MARK: - Dosya tablosu

    private var fileTable: some View {
        Table(viewModel.relatedFiles) {
            TableColumn("Seç") { file in
                Toggle(
                    "",
                    isOn: Binding(
                        get: { viewModel.selectedFileIDs.contains(file.id) },
                        set: { viewModel.setFileSelection(file.id, selected: $0) }
                    )
                )
                .toggleStyle(.checkbox)
                .labelsHidden()
                .disabled(file.deletionState.isCompleted || isBlocked(file))
            }
            .width(36)

            TableColumn("Öğe") { file in
                VStack(alignment: .leading, spacing: 1) {
                    Text(file.url.lastPathComponent)
                        .lineLimit(1)
                    Text(file.url.deletingLastPathComponent().path)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                .help(file.url.path)
            }
            .width(min: 220, ideal: 320)

            TableColumn("Tür") { file in
                Text(file.kind.title)
                    .foregroundStyle(.secondary)
            }
            .width(min: 110, ideal: 140)

            TableColumn("Boyut") { file in
                Text(Format.bytes(file.size))
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .width(90)

            TableColumn("İlişki") { file in
                HStack(spacing: 4) {
                    Badge(text: file.confidence.title, style: file.confidence == .certain ? .success : .warning)
                    if file.isShared {
                        Badge(text: "Paylaşımlı", style: .danger)
                    }
                }
                .help(file.reason)
            }
            .width(150)

            TableColumn("Silme Durumu") { file in
                Text(file.deletionState.title)
                    .font(.callout)
                    .foregroundStyle(deletionColor(file.deletionState))
                    .lineLimit(2)
                    .help(file.deletionState.title)
            }
            .width(min: 140, ideal: 190)
        }
        .alternatingRowBackgrounds()
        .tableStyle(.inset)
        .flexibleTable()
    }

    private func isBlocked(_ file: RelatedFile) -> Bool {
        if case .blocked = file.deletionState { return true }
        return false
    }

    private func deletionColor(_ state: DeletionState) -> Color {
        switch state {
        case .pending: .secondary
        case .trashed, .deletedPrivileged: .green
        case .failed, .blocked: .orange
        }
    }

    private var actionBar: some View {
        HStack(spacing: 10) {
            Button("Tümünü Seç") { viewModel.selectAll(true) }
                .disabled(!viewModel.hasPendingFiles)
            Button("Seçimi Kaldır") { viewModel.selectAll(false) }
                .disabled(viewModel.selectedFileIDs.isEmpty)
            Button("Yalnızca Kesin Eşleşenler") { viewModel.selectCertainOnly() }
                .disabled(!viewModel.hasPendingFiles)

            Spacer()

            if !viewModel.failedFiles.isEmpty {
                Button {
                    Task { await viewModel.removeSelected(elevated: true) }
                } label: {
                    Label("Başarısızları Yönetici Yetkisiyle Sil", systemImage: "lock.open")
                }
                .disabled(viewModel.isRemoving)
                .help("Çöp'e taşınamayan öğeler yönetici parolası onayıyla kalıcı olarak silinir")
            }

            Button(role: .destructive) {
                showingConfirmation = true
            } label: {
                if viewModel.isRemoving {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Label("Seçilenleri Çöp'e Taşı", systemImage: "trash")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(viewModel.selectedFiles.isEmpty || viewModel.isRemoving)
        }
        .controlSize(.small)
    }
}

private struct AppRow: View {
    let app: InstalledApp
    let sizeText: String

    var body: some View {
        HStack(spacing: 10) {
            AppIconView(path: app.bundleURL.path, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .lineLimit(1)
                    if app.isProtected {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Text(app.bundleIdentifier)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 6)
            Text(sizeText)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }
}
