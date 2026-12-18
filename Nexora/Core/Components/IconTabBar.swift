import SwiftUI

/// Üst bölümdeki simgeli sekme çubuğunda tek bir sekme.
struct IconTab<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    let systemImage: String
    /// Sağda gösterilen isteğe bağlı sayı.
    var badge: Int?

    var id: Value { value }

    init(value: Value, title: String, systemImage: String, badge: Int? = nil) {
        self.value = value
        self.title = title
        self.systemImage = systemImage
        self.badge = badge
    }
}

/// Simgelerden oluşan, seçili sekmeyi vurgulayan üst sekme çubuğu.
struct IconTabBar<Value: Hashable>: View {
    let tabs: [IconTab<Value>]
    @Binding var selection: Value
    /// false ise yalnızca simgeler gösterilir (dar paneller için).
    var showsTitle: Bool = true

    @State private var hoveredTab: Value?

    var body: some View {
        HStack(spacing: 6) {
            ForEach(tabs) { tab in
                let isSelected = tab.value == selection
                let isHovered = tab.value == hoveredTab

                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        selection = tab.value
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 15, weight: .medium))
                        if showsTitle {
                            Text(tab.title)
                                .font(.callout.weight(isSelected ? .semibold : .regular))
                        }
                        if let badge = tab.badge {
                            Text("\(badge)")
                                .font(.caption2.weight(.medium))
                                .monospacedDigit()
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.quaternary, in: .capsule)
                        }
                    }
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(backgroundColor(isSelected: isSelected, isHovered: isHovered))
                    )
                    .overlay(alignment: .bottom) {
                        if isSelected {
                            Capsule()
                                .fill(Color.accentColor)
                                .frame(height: 2)
                                .padding(.horizontal, 10)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .onHover { hovering in
                    withAnimation(.easeOut(duration: 0.12)) {
                        if hovering {
                            hoveredTab = tab.value
                        } else if hoveredTab == tab.value {
                            hoveredTab = nil
                        }
                    }
                }
                .help(tab.title)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 1)
        )
    }

    private func backgroundColor(isSelected: Bool, isHovered: Bool) -> Color {
        if isSelected { return Color.accentColor.opacity(0.12) }
        if isHovered { return Color.primary.opacity(0.06) }
        return .clear
    }
}
