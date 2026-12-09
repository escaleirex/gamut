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
            view.textStorage?.setAttributedString(
                Self.styled(Markdown.attributed(markdown), size: size, color: color))
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView view: NSTextView, context: Context)
        -> CGSize?
    {
        let width = proposal.width ?? 400
        guard let container = view.textContainer, let layout = view.layoutManager else {
            return nil
        }
        container.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
        layout.ensureLayout(for: container)
        return CGSize(width: width, height: ceil(layout.usedRect(for: container).height))
    }

    /// Bold, italic and code come from the markdown's inline intents; the rest is plain.
    static func styled(_ text: AttributedString, size: CGFloat, color: NSColor)
        -> NSAttributedString
    {
        let result = NSMutableAttributedString()
        for run in text.runs {
            let intent = run.inlinePresentationIntent ?? []
            var font = NSFont.systemFont(ofSize: size)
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
            result.append(
                NSAttributedString(
                    string: String(text[run.range].characters), attributes: attributes))
        }
        return result
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var onSelection: @MainActor (String?) -> Void
        var rendered = ""

        init(_ onSelection: @escaping @MainActor (String?) -> Void) {
            self.onSelection = onSelection
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            let range = view.selectedRange()
            let selected =
                range.length > 0 ? (view.string as NSString).substring(with: range) : nil
            onSelection(selected.flatMap(AgentReply.normalizedPrompt))
        }
    }
}
