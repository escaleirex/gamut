import AppKit
import GamutCore
import SwiftUI

/// What was copied lately. Click a row, or press ⌘1–9, to paste it where you were typing.
struct ClipboardView: View {
    let model: NotchModel

    private var shown: [ClipItem] { model.clipboard.matching(model.clipQuery) }

    var body: some View {
        list.foregroundStyle(.white)
    }

    private var list: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text("Clipboard").font(.system(size: 15, weight: .bold))
                Text("\(model.clipboard.items.count)")
                    .font(.system(size: 10, weight: .semibold))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(.white.opacity(0.12)))
                Spacer()
                Text("⌘1–9 to paste").font(.system(size: 11)).foregroundStyle(.white.opacity(0.4))
                Button {
                    model.clipboard.clear()
                } label: {
                    Text("Clear").font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Capsule().fill(.white.opacity(0.12)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.notch)
            }
            search
            if !model.settings.keepClipboardHistory {
                note("Clipboard history is off in Settings → General → Privacy.")
            } else if shown.isEmpty {
                note(model.clipQuery.isEmpty ? "Things you copy show up here." : "Nothing matches.")
            } else {
                PageScroll(still: model.renderingStill) {
                    VStack(spacing: 2) {
                        ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                            ClipRow(model: model, item: item, number: index < 9 ? index + 1 : nil)
                        }
                    }
                }
            }
        }
    }

    private var search: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.4))
            if model.renderingStill {
                Text("Search clipboard").foregroundStyle(.white.opacity(0.4))
                Spacer()
            } else {
                TextField(
                    "Search clipboard",
                    text: Binding(get: { model.clipQuery }, set: { model.clipQuery = $0 })
                )
                .textFieldStyle(.plain)
            }
        }
        .font(.system(size: 12))
        .padding(.horizontal, 10).frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.08)))
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ClipRow: View {
    let model: NotchModel
    let item: ClipItem
    let number: Int?

    var body: some View {
        HStack(spacing: 10) {
            badge
            content
            Spacer(minLength: 8)
            Button {
                model.clipboard.togglePin(item.id)
            } label: {
                Image(systemName: item.pinned ? "pin.fill" : "pin")
                    .font(.system(size: 10))
                    .foregroundStyle(item.pinned ? Brand.amber : .white.opacity(0.25))
                    .frame(width: 20, height: 20).contentShape(Rectangle())
            }
            .buttonStyle(.notch)
            .help(item.pinned ? "Unpin" : "Pin so it stays")
            if let number {
                Text("\(number)").font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(width: 20, height: 20)
                    .background(RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.1)))
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .frame(minHeight: 40)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.0001))
        )
        .contentShape(Rectangle())
        .onTapGesture { model.onPasteClip(item) }
        .background {
            if let number {
                Button("") { model.onPasteClip(item) }
                    .keyboardShortcut(KeyEquivalent(Character("\(number)")), modifiers: .command)
                    .opacity(0).allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch item.kind {
        case .image:
            HStack(spacing: 8) {
                if let data = item.imageData, let image = NSImage(data: data) {
                    Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
                        .frame(width: 44, height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("Image").font(.system(size: 12, weight: .semibold))
                    Text(item.text).font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                }
            }
        default:
            Text(item.text.replacingOccurrences(of: "\n", with: " "))
                .font(.system(size: 12)).lineLimit(1).truncationMode(.tail)
                .foregroundStyle(.white.opacity(0.9))
        }
    }

    @ViewBuilder private var badge: some View {
        switch item.kind {
        case .color:
            Circle().fill(Color(hexString: item.text) ?? .gray).frame(width: 26, height: 26)
        default:
            let (symbol, tint): (String, Color) =
                switch item.kind {
                case .link: ("link", Color(hex: 0x0A84FF))
                case .image: ("photo", Color(hex: 0xC084FC))
                default: ("text.alignleft", .white.opacity(0.6))
                }
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(Circle().fill(tint.opacity(0.18)))
        }
    }
}

extension Color {
    /// `#RGB` or `#RRGGBB`.
    init?(hexString: String) {
        var digits = hexString.trimmingCharacters(in: .whitespaces).dropFirst()
        if digits.count == 3 { digits = Substring(digits.map { "\($0)\($0)" }.joined()) }
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return nil }
        self.init(hex: value)
    }
}
