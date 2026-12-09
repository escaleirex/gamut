import AppKit
import GamutCore
import SwiftUI

/// Called with the text the user has selected, or nil once the selection is gone.
private struct SelectionHandlerKey: EnvironmentKey {
    static let defaultValue: (@MainActor (String?) -> Void)? = nil
}

extension EnvironmentValues {
    /// When set, markdown text is selectable and reports what is selected.
    var onTextSelection: (@MainActor (String?) -> Void)? {
        get { self[SelectionHandlerKey.self] }
        set { self[SelectionHandlerKey.self] = newValue }
    }
}

/// Markdown as selectable text. SwiftUI's `Text` can't say what is selected, so the quote
/// action needs an `NSTextView` underneath.
struct SelectableText: NSViewRepresentable {
    let markdown: String
    var size: CGFloat = 12
    var color: NSColor = .white.withAlphaComponent(0.92)
    let onSelection: @MainActor (String?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onSelection) }

    func makeNSView(context: Context) -> NSTextView {
        let view = NSTextView()
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        view.selectedTextAttributes = [.backgroundColor: NSColor.white.withAlphaComponent(0.25)]
        view.delegate = context.coordinator
        return view
    }

    func updateNSView(_ view: NSTextView, context: Context) {
        context.coordinator.onSelection = onSelection
        if context.coordinator.rendered != markdown {
            context.coordinator.rendered = markdown
            // Replacing the text resets the selection; that must not look like the user
            // deselecting, which would drop the quote they are making in another message.
            context.coordinator.updating = true
            defer {
                context.coordinator.updating = false
                context.coordinator.hadSelection = false
            }
            view.textStorage?.setAttributedString(
                Self.styled(markdown, size: size, color: color))
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView view: NSTextView, context: Context)
        -> CGSize?
    {
        let width = max(proposal.width ?? 400, 40)
        guard let container = view.textContainer, let layout = view.layoutManager else {
            return nil
        }
        view.setFrameSize(NSSize(width: width, height: view.frame.height))
        container.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        layout.ensureLayout(for: container)
        return CGSize(width: width, height: ceil(layout.usedRect(for: container).height) + 1)
    }

    /// The whole message as one attributed string, so a selection can span paragraphs.
    static func styled(_ text: String, size: CGFloat, color: NSColor) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let blocks = Markdown.blocks(text)
        for (index, block) in blocks.enumerated() {
            let last = index == blocks.count - 1
            let style = NSMutableParagraphStyle()
            style.paragraphSpacing = last ? 0 : 6
            style.lineSpacing = 1.5
            var body: NSAttributedString
            switch block {
            case .heading(let level, let text):
                body = inline(
                    text, size: level == 1 ? size + 2 : size + 1, weight: .semibold, color: color)
            case .paragraph(let text):
                body = inline(text, size: size, color: color)
            case .bullet(let indent, let text):
                body = listItem("•", text, indent: indent, style: style, size: size, color: color)
            case .numbered(let number, let indent, let text):
                body = listItem(
                    "\(number).", text, indent: indent, style: style, size: size, color: color)
            case .quote(let text):
                style.firstLineHeadIndent = 10
                style.headIndent = 10
                body = inline(text, size: size, color: color.withAlphaComponent(0.65))
            case .code(let text):
                style.firstLineHeadIndent = 6
                style.headIndent = 6
                body = NSAttributedString(
                    string: text,
                    attributes: [
                        .font: NSFont.monospacedSystemFont(ofSize: size - 1, weight: .regular),
                        .foregroundColor: color,
                        .backgroundColor: NSColor.white.withAlphaComponent(0.08),
                    ])
            case .rule:
                body = NSAttributedString(
                    string: "———", attributes: [.foregroundColor: color.withAlphaComponent(0.3)])
            }
            let paragraph = NSMutableAttributedString(attributedString: body)
            paragraph.addAttribute(
                .paragraphStyle, value: style, range: NSRange(location: 0, length: paragraph.length)
            )
            result.append(paragraph)
            if !last { result.append(NSAttributedString(string: "\n")) }
        }
        return result
    }

    private static func listItem(
        _ marker: String, _ text: String, indent: Int, style: NSMutableParagraphStyle,
        size: CGFloat, color: NSColor
    ) -> NSAttributedString {
        let base = CGFloat(indent) * 14
        style.firstLineHeadIndent = base
        style.headIndent = base + 16
        style.tabStops = [NSTextTab(textAlignment: .left, location: base + 16)]
        let line = NSMutableAttributedString(
            string: "\(marker)\t",
            attributes: [
                .font: NSFont.systemFont(ofSize: size),
                .foregroundColor: color.withAlphaComponent(0.55),
            ])
        line.append(inline(text, size: size, color: color))
        return line
    }

    /// Bold, italic, code and links come from the markdown's inline intents.
    private static func inline(
        _ text: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor
    ) -> NSAttributedString {
        let attributed = Markdown.attributed(text)
        let result = NSMutableAttributedString()
        for run in attributed.runs {
            let intent = run.inlinePresentationIntent ?? []
            var font = NSFont.systemFont(ofSize: size, weight: weight)
            if intent.contains(.code) {
                font = .monospacedSystemFont(ofSize: size - 1, weight: .regular)
            } else if intent.contains(.stronglyEmphasized) {
                font = .systemFont(ofSize: size, weight: .semibold)
            }
            if intent.contains(.emphasized) {
                font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
            }
            var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
            if let link = run.link { attributes[.link] = link }
            if intent.contains(.code) {
                attributes[.backgroundColor] = NSColor.white.withAlphaComponent(0.1)
            }
            result.append(
                NSAttributedString(
                    string: String(attributed[run.range].characters), attributes: attributes))
        }
        return result
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var onSelection: @MainActor (String?) -> Void
        var rendered = ""
        var updating = false
        /// Only the view that reported a selection may report that it is gone.
        var hadSelection = false

        init(_ onSelection: @escaping @MainActor (String?) -> Void) {
            self.onSelection = onSelection
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !updating, let view = notification.object as? NSTextView else { return }
            let range = view.selectedRange()
            let selected =
                (range.length > 0 ? (view.string as NSString).substring(with: range) : nil)
                .flatMap(AgentReply.normalizedPrompt)
            guard selected != nil || hadSelection else { return }
            hadSelection = selected != nil
            onSelection(selected)
        }
    }
}
