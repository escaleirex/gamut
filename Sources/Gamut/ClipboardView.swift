import AppKit
import GamutCore
import SwiftUI

/// What was copied lately, as a shelf of cards that show what each one is. Click a card, or
/// press ⌘1–9, to paste it where you were typing.
struct ClipboardView: View {
    let model: NotchModel

    private var shown: [ClipItem] { model.clipboard.matching(model.clipQuery) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header.padding(.trailing, 16)
            if !model.settings.keepClipboardHistory {
                note("Clipboard history is off in Settings → General → Privacy.")
            } else if shown.isEmpty {
                note(model.clipQuery.isEmpty ? "Things you copy show up here." : "Nothing matches.")
            } else {
                shelf
            }
        }
        .foregroundStyle(.white)
        // The shelf runs to the island's right and bottom edges instead of stopping at the page margin.
        .padding(.trailing, -16)
        .padding(.bottom, -10)
    }

    private var header: some View {
        HStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("Clipboard").font(.system(size: 15, weight: .bold))
                Text("\(model.clipboard.items.count)")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.35))
            }
            search
            Button("Clear") { model.clipboard.clear() }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
                .disabled(model.clipboard.items.allSatisfy(\.pinned))
        }
    }

    private var search: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.35))
            if model.renderingStill {
                Text("Search").foregroundStyle(.white.opacity(0.35))
                Spacer()
            } else {
                TextField(
                    "Search", text: Binding(get: { model.clipQuery }, set: { model.clipQuery = $0 })
                )
                .textFieldStyle(.plain)
            }
        }
        .font(.system(size: 12))
        .padding(.horizontal, 10).frame(height: 26)
        .background(Capsule().fill(.white.opacity(0.06)))
        .frame(maxWidth: 260)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    @ViewBuilder private var shelf: some View {
        let cards = HStack(spacing: 10) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                ClipCard(model: model, item: item, number: index < 9 ? index + 1 : nil)
            }
        }
        if model.renderingStill {
            cards.frame(maxWidth: .infinity, alignment: .leading).clipped()
        } else {
            // Room inside the scroll view for a hovered card to grow, without moving the shelf.
            ScrollView(.horizontal) { cards.padding(6) }.scrollIndicators(.never).padding(-6)
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// One copy: a large preview on top, what it is and its shortcut underneath.
private struct ClipCard: View {
    let model: NotchModel
    let item: ClipItem
    let number: Int?
    @State private var hovering = false

    private static let width: CGFloat = 148
    /// The preview sits inset in the glass card, its corners concentric with the card's.
    private static let inset: CGFloat = 6
    private static let radius: CGFloat = 18
    private static let previewHeight: CGFloat = 106

    var body: some View {
        let card = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        let inner = RoundedRectangle(cornerRadius: Self.radius - Self.inset, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            preview
                .frame(width: Self.width - 2 * Self.inset, height: Self.previewHeight)
                .background(.white.opacity(0.05))
                .clipShape(inner)
                .overlay(inner.strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
                .overlay(alignment: .topTrailing) { pin }
            HStack(spacing: 6) {
                Text(label).lineLimit(1)
                Spacer(minLength: 4)
                if let number { Text("⌘\(number)").monospacedDigit() }
            }
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(.white.opacity(0.5))
            .padding(.horizontal, 6)
            .frame(height: 30)
        }
        .padding([.horizontal, .top], Self.inset)
        .frame(width: Self.width)
        .glassSurface(card, fallback: hovering ? 0.1 : 0.06)
        .overlay {
            card.strokeBorder(.white.opacity(hovering ? 0.22 : 0), lineWidth: 1)
        }
        .scaleEffect(hovering ? 1.03 : 1)
        .animation(.snappy(duration: 0.18), value: hovering)
        .contentShape(card)
        .onHover { hovering = $0 }
        .onTapGesture { model.onPasteClip(item) }
        .help("Paste")
        .background {
            if let number {
                Button("") { model.onPasteClip(item) }
                    .keyboardShortcut(KeyEquivalent(Character("\(number)")), modifiers: .command)
                    .opacity(0).allowsHitTesting(false)
            }
        }
    }

    @ViewBuilder private var pin: some View {
        if item.pinned || hovering {
            Button {
                model.clipboard.togglePin(item.id)
            } label: {
                Image(systemName: item.pinned ? "pin.fill" : "pin")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(item.pinned ? Brand.amber : .white.opacity(0.8))
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(.black.opacity(0.55)))
                    .contentShape(Circle())
            }
            .buttonStyle(.notch)
            .help(item.pinned ? "Unpin" : "Pin so it stays")
            .padding(5)
        }
    }

    @ViewBuilder private var preview: some View {
        switch item.kind {
        case .image:
            if let data = item.imageData, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                placeholder("photo")
            }
        case .color:
            let color = Color(hexString: item.text) ?? .gray
            color.overlay(alignment: .bottomLeading) {
                Text(item.text.uppercased())
                    .font(.system(size: 12, weight: .semibold).monospaced())
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 3)
                    .padding(10)
            }
        case .link:
            let url = URL(string: item.text.trimmingCharacters(in: .whitespacesAndNewlines))
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: "link").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x0A84FF))
                Spacer(minLength: 0)
                Text((url?.host() ?? item.text).replacingOccurrences(of: "www.", with: ""))
                    .font(.system(size: 13, weight: .semibold)).lineLimit(2)
                let path = url?.path() ?? ""
                if path.count > 1 {
                    Text(path).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5))
                        .lineLimit(2).truncationMode(.middle)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(hex: 0x0A84FF).opacity(0.1))
        case .text:
            Text(item.text.trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.system(size: 12))
                .lineSpacing(2)
                .foregroundStyle(.white.opacity(0.88))
                .lineLimit(6)
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func placeholder(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 24)).foregroundStyle(.white.opacity(0.3))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// What it is, and when it was copied.
    private var label: String {
        let kind: String =
            switch item.kind {
            case .image: item.text
            case .color: "Color"
            case .link: "Link"
            case .text: "Text"
            }
        let age = Date().timeIntervalSince(item.copiedAt)
        let when =
            age < 60
            ? "now" : age < 3600 ? "\(Int(age / 60))m" : age < 86400 ? "\(Int(age / 3600))h" : "1d+"
        return "\(kind) · \(when)"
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
