import SwiftUI

/// Yüklenme durumu.
struct LoadingStateView: View {
    var message: String = "Yükleniyor…"

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            Text(message)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }
}

/// Boş liste / sonuç yok durumu.
struct EmptyStateView: View {
    let title: String
    let message: String
    let systemImage: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            Text(message)
        } actions: {
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}

/// Hata durumu.
struct ErrorStateView: View {
    let title: String
    let message: String
    var retryTitle: String = "Yeniden Dene"
    var retry: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            if let retry {
                Button(retryTitle, action: retry)
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }
}

/// Satır içi bilgi / uyarı bandı.
struct InlineNotice: View {
    enum Style {
        case info
        case warning
        case error
        case success

        var color: Color {
            switch self {
            case .info: .secondary
            case .warning: .orange
            case .error: .red
            case .success: .green
            }
        }

        var systemImage: String {
            switch self {
            case .info: "info.circle"
            case .warning: "exclamationmark.triangle"
            case .error: "xmark.octagon"
            case .success: "checkmark.circle"
            }
        }
    }

    let message: String
    var style: Style = .info

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: style.systemImage)
                .foregroundStyle(style.color)
            Text(message)
                .font(.callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(10)
        // Metin çok dar bir genişlikte satırlara bölünüp görünümü aşırı
        // yükseltmesin diye alt sınır konur (pencere boyutlandırma hesabı için).
        .frame(minWidth: 320, alignment: .leading)
        .background(style.color.opacity(0.1), in: .rect(cornerRadius: 8))
    }
}
