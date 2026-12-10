import AppKit
import GamutCore
import SwiftUI

/// Lets the formatting bar reach the text view the editor made.
@MainActor
final class NoteEditorController {
    weak var textView: NoteTextView?
}

/// A rich-text editor for one note: Notes' paragraph styles, bold, italic, underline,
/// strikethrough and bulleted lists. Text is always drawn white; colours never reach Notes.
struct RichNoteEditor: NSViewRepresentable {
    let text: NSAttributedString
    let revision: Int
    let editable: Bool
    let controller: NoteEditorController
    let onChange: (NSAttributedString) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onChange: onChange) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        let view = NoteTextView()
        view.isRichText = true
        view.allowsUndo = true
        view.drawsBackground = false
        view.insertionPointColor = .white
        view.textContainerInset = NSSize(width: 2, height: 6)
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isVerticallyResizable = true
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.typingAttributes = NoteTextView.bodyAttributes
        view.delegate = context.coordinator
        view.textStorage?.delegate = context.coordinator
        scroll.documentView = view
        controller.textView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NoteTextView else { return }
        context.coordinator.onChange = onChange
        controller.textView = view
        view.isEditable = editable
        guard context.coordinator.revision != revision else { return }
        context.coordinator.revision = revision
        context.coordinator.loading = true
        view.textStorage?.setAttributedString(text)
        view.undoManager?.removeAllActions()
        view.setSelectedRange(NSRange(location: 0, length: 0))
        view.scroll(.zero)
        context.coordinator.loading = false
    }

    final class Coordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
        var onChange: (NSAttributedString) -> Void
        var revision = -1
        var loading = false

        init(onChange: @escaping (NSAttributedString) -> Void) {
            self.onChange = onChange
        }

        func textDidChange(_ notification: Notification) {
            guard !loading, let view = notification.object as? NSTextView else { return }
            onChange(NSAttributedString(attributedString: view.attributedString()))
        }

        /// Pasted or loaded text keeps its styles but not its colour.
        func textStorage(
            _ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
            range editedRange: NSRange, changeInLength delta: Int
        ) {
            textStorage.addAttribute(.foregroundColor, value: NSColor.white, range: editedRange)
        }
    }
}

/// ⌘B, ⌘I and ⌘U work without a Format menu, which the island's app doesn't have.
final class NoteTextView: NSTextView {
    static let bodyAttributes: [NSAttributedString.Key: Any] = [
        .font: AppleNotes.Style.body.font, .foregroundColor: NSColor.white,
    ]

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
            window?.firstResponder === self
        else { return super.performKeyEquivalent(with: event) }
        switch event.charactersIgnoringModifiers {
        case "b": toggle(.boldFontMask)
        case "i": toggle(.italicFontMask)
        case "u": toggle(.underlineStyle)
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    // MARK: Formatting

    func toggle(_ trait: NSFontTraitMask) {
        let manager = NSFontManager.shared
        restyle { storage, range in
            var all = true
            storage.enumerateAttribute(.font, in: range) { value, _, _ in
                let font = value as? NSFont ?? AppleNotes.Style.body.font
                if !manager.traits(of: font).contains(trait) { all = false }
            }
            storage.enumerateAttribute(.font, in: range) { value, run, _ in
                let font = value as? NSFont ?? AppleNotes.Style.body.font
                let changed =
                    all
                    ? manager.convert(font, toNotHaveTrait: trait)
                    : manager.convert(font, toHaveTrait: trait)
                storage.addAttribute(.font, value: changed, range: run)
            }
        } typing: { attributes in
            let font = attributes[.font] as? NSFont ?? AppleNotes.Style.body.font
            attributes[.font] =
                manager.traits(of: font).contains(trait)
                ? manager.convert(font, toNotHaveTrait: trait)
                : manager.convert(font, toHaveTrait: trait)
        }
    }

    /// Underline or strikethrough, on or off for the whole selection.
    func toggle(_ key: NSAttributedString.Key) {
        restyle { storage, range in
            var all = true
            storage.enumerateAttribute(key, in: range) { value, _, _ in
                if (value as? Int ?? 0) == 0 { all = false }
            }
            if all {
                storage.removeAttribute(key, range: range)
            } else {
                storage.addAttribute(key, value: NSUnderlineStyle.single.rawValue, range: range)
            }
        } typing: { attributes in
            attributes[key] =
                (attributes[key] as? Int ?? 0) == 0 ? NSUnderlineStyle.single.rawValue : nil
        }
    }

    /// Title, heading or body for the paragraphs the selection touches; italics
    /// stay, and bold goes with the size.
    func apply(_ style: AppleNotes.Style) {
        let paragraphs = (string as NSString).paragraphRange(for: selectedRange())
        let manager = NSFontManager.shared
        let change = { (font: NSFont?) -> NSFont in
            let italic = font.map { manager.traits(of: $0).contains(.italicFontMask) } ?? false
            return italic ? manager.convert(style.font, toHaveTrait: .italicFontMask) : style.font
        }
        if paragraphs.length > 0, shouldChangeText(in: paragraphs, replacementString: nil),
            let storage = textStorage
        {
            storage.beginEditing()
            storage.enumerateAttribute(.font, in: paragraphs) { value, run, _ in
                storage.addAttribute(.font, value: change(value as? NSFont), range: run)
            }
            storage.endEditing()
            didChangeText()
        }
        typingAttributes[.font] = change(typingAttributes[.font] as? NSFont)
    }

    /// Bullets on, or off, for the paragraphs the selection touches.
    func toggleList() {
        let string = self.string as NSString
        let paragraphs = string.paragraphRange(for: selectedRange())
        let probe = min(paragraphs.location, max((textStorage?.length ?? 1) - 1, 0))
        let isList =
            (textStorage?.length ?? 0) > 0
            && ((textStorage?.attribute(.paragraphStyle, at: probe, effectiveRange: nil)
                as? NSParagraphStyle)?.textLists.isEmpty == false)
        let result = NSMutableAttributedString()
        string.enumerateSubstrings(in: paragraphs, options: .byParagraphs) {
            _, range, enclosing, _ in
            guard let storage = self.textStorage else { return }
            let line = NSMutableAttributedString(
                attributedString: storage.attributedSubstring(from: enclosing))
            let style = NSMutableParagraphStyle()
            if isList {
                if let marker = line.string.range(of: "^\t[^\t]*\t", options: .regularExpression) {
                    line.deleteCharacters(in: NSRange(marker, in: line.string))
                }
            } else {
                let attributes =
                    range.length > 0
                    ? storage.attributes(at: range.location, effectiveRange: nil)
                    : self.typingAttributes
                line.insert(NSAttributedString(string: "\t•\t", attributes: attributes), at: 0)
                style.textLists = [NSTextList(markerFormat: .disc, options: 0)]
                style.headIndent = 22
                style.tabStops = [
                    NSTextTab(type: .leftTabStopType, location: 8),
                    NSTextTab(type: .leftTabStopType, location: 22),
                ]
            }
            line.addAttribute(
                .paragraphStyle, value: style, range: NSRange(location: 0, length: line.length))
            result.append(line)
        }
        if paragraphs.length == 0 {
            // An empty last line: start a list there.
            guard !isList else { return }
            let style = NSMutableParagraphStyle()
            style.textLists = [NSTextList(markerFormat: .disc, options: 0)]
            style.headIndent = 22
            var attributes = typingAttributes
            attributes[.paragraphStyle] = style
            result.append(NSAttributedString(string: "\t•\t", attributes: attributes))
        }
        insertText(result, replacementRange: paragraphs)
    }

    /// Runs a change on the selection, or on the typing attributes when nothing is selected.
    private func restyle(
        _ change: (NSTextStorage, NSRange) -> Void,
        typing: (inout [NSAttributedString.Key: Any]) -> Void
    ) {
        let range = selectedRange()
        guard range.length > 0 else {
            typing(&typingAttributes)
            return
        }
        guard let storage = textStorage, shouldChangeText(in: range, replacementString: nil)
        else { return }
        storage.beginEditing()
        change(storage, range)
        storage.endEditing()
        didChangeText()
    }
}
