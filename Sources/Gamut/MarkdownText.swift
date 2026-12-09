import GamutCore
import SwiftUI

/// A chat message with its markdown laid out: headings, lists, quotes and code blocks.
struct MarkdownText: View {
    let text: String
    @Environment(\.onTextSelection) private var onSelection

    var body: some View {
        if let onSelection {
            // One text view for the whole message, so a selection can span paragraphs.
            SelectableText(markdown: text, onSelection: onSelection)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(Markdown.blocks(text).enumerated()), id: \.offset) { _, block in
                    view(for: block)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func view(for block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(Markdown.attributed(text))
                .font(.system(size: level == 1 ? 14 : 13, weight: .semibold))
                .padding(.top, 2)
        case .paragraph(let text):
            Text(Markdown.attributed(text))
        case .bullet(let indent, let text):
            item("•", text, indent: indent)
        case .numbered(let number, let indent, let text):
            item("\(number).", text, indent: indent)
        case .quote(let text):
            Text(Markdown.attributed(text))
                .foregroundStyle(.white.opacity(0.65))
                .padding(.leading, 8)
                .overlay(alignment: .leading) {
                    Rectangle().fill(.white.opacity(0.3)).frame(width: 2)
                }
        case .code(let text):
            Text(text)
                .font(.system(size: 11, design: .monospaced))
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 6))
        case .rule:
            Divider().overlay(.white.opacity(0.2))
        }
    }

    private func item(_ marker: String, _ text: String, indent: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(marker).foregroundStyle(.white.opacity(0.55))
            Text(Markdown.attributed(text))
        }
        .padding(.leading, CGFloat(indent) * 12)
    }
}
