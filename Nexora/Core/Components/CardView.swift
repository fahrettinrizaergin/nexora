import SwiftUI

/// Başlık ve içerikten oluşan standart kart kapsayıcısı.
struct CardView<Content: View>: View {
    let title: String?
    let systemImage: String?
    let accessory: AnyView?
    let content: Content

    init(
        title: String? = nil,
        systemImage: String? = nil,
        accessory: AnyView? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.accessory = accessory
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if title != nil || accessory != nil {
                HStack(spacing: 8) {
                    if let title {
                        HStack(spacing: 10) {
                            if let systemImage {
                                Image(systemName: systemImage)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.tint)
                                    .frame(width: 26, height: 26)
                                    .background(.tint.opacity(0.12), in: .rect(cornerRadius: 7))
                            }
                            Text(title)
                                .font(.headline)
                        }
                    }
                    Spacer(minLength: 8)
                    accessory
                }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 1)
        )
    }
}

/// Sayfa başlığı: başlık, alt başlık ve sağ tarafta araç çubuğu öğeleri.
struct FeatureHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    let systemImage: String
    @ViewBuilder let trailing: () -> Trailing

    init(
        title: String,
        subtitle: String,
        systemImage: String,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(.tint)
                .frame(width: 36, height: 36)
                .background(.tint.opacity(0.12), in: .rect(cornerRadius: 9))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title2.weight(.semibold))
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            trailing()
        }
    }
}

/// Küçük etiket rozeti.
struct Badge: View {
    enum Style {
        case neutral
        case accent
        case success
        case warning
        case danger

        var foreground: Color {
            switch self {
            case .neutral: .secondary
            case .accent: .accentColor
            case .success: .green
            case .warning: .orange
            case .danger: .red
            }
        }
    }

    let text: String
    var style: Style = .neutral

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(style.foreground)
            // Tablo hücrelerinde sıkıştırılmaması için sabit boyut.
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(style.foreground.opacity(0.12), in: .capsule)
    }
}

/// Yatay doluluk çubuğu.
struct UsageBar: View {
    let value: Double
    var tint: Color = .accentColor
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.quaternary)
                Capsule()
                    .fill(tint)
                    .frame(width: proxy.size.width * min(max(value, 0), 1))
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.35), value: value)
        .accessibilityValue(Format.percent(value))
    }
}

/// Küçük anahtar–değer satırı.
struct KeyValueRow: View {
    let key: String
    let value: String
    var valueColor: Color = .primary

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(key)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .foregroundStyle(valueColor)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .font(.callout)
    }
}
