import SwiftUI

/// The pieces the Settings window is made of: the island's cards (glass, 14 pt continuous
/// corners, 12 pt semibold titles) with plain rows of a label on the left and a control on the right.
private enum Tone {
    static let title = Color.white.opacity(0.88)
    static let label = Color.white
    static let detail = Color.white.opacity(0.62)  // 4.5:1 or better on the night ground
}

/// A glass card with a title, like the island's `PageCard`, holding the rows of one group.
struct SettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Tone.title)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(RoundedRectangle(cornerRadius: 14, style: .continuous), fallback: 0.07)
    }
}

/// A label (with an optional line of explanation) and its control.
struct SettingRow<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder let control: Control
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Tone.label)
                if let detail { SettingNote(detail) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control.fixedSize()
        }
        .frame(minHeight: 30)
        .opacity(isEnabled ? 1 : 0.45)
    }
}

/// A row whose control is a switch.
struct SettingToggle: View {
    let title: String
    var detail: String?
    @Binding var isOn: Bool

    var body: some View {
        SettingRow(title: title, detail: detail) {
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch)
        }
    }
}

/// The small grey line under a row or at the end of a card.
struct SettingNote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(Tone.detail)
            .lineSpacing(1.5)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    /// A text field in the island's flat style: a quiet dark well instead of AppKit's bezel.
    func settingsField() -> some View {
        textFieldStyle(.plain)
            .font(.system(size: 13))
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.black.opacity(0.28))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(.white.opacity(0.1)))
    }
}

/// One entry of the sidebar: a glass pill when chosen, a faint wash under the pointer.
struct SettingsSidebarItem: View {
    let title: String
    let symbol: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol).font(.system(size: 13, weight: .medium)).frame(width: 18)
                Text(title).font(.system(size: 13, weight: selected ? .semibold : .medium))
                Spacer(minLength: 0)
            }
            .foregroundStyle(selected ? Color.white : Color.white.opacity(0.74))
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background {
                let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                if selected {
                    Color.clear.glassSurface(shape, fallback: 0.16, tint: Brand.lavender)
                } else {
                    shape.fill(.white.opacity(hovering ? 0.07 : 0))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.notch)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
