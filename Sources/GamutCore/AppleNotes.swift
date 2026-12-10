import AppKit

/// A note in the macOS Notes app.
public struct AppleNote: Identifiable, Equatable, Sendable {
    public let id: String
    public var name: String
    public let folder: String
    public var modified: Date

    public init(id: String, name: String, folder: String, modified: Date) {
        self.id = id
        self.name = name
        self.folder = folder
        self.modified = modified
    }
}

/// The Notes app through AppleScript: its notes are HTML, which becomes rich text here and back.
public enum AppleNotes {
    public static let bundleID = "com.apple.Notes"

    /// Notes moved to the bin stay in this folder for 30 days; they are not listed.
    // shortcut: matched by name in the languages seen so far; add others if they show up.
    static let binFolders = [
        "Recently Deleted", "Apagadas recentemente", "Eliminadas recentemente",
        "Apagados recentemente",
    ]

    /// Rows of `id \t name \t folder \t modified (Unix seconds)`, every folder but the bin.
    public static var listScript: String {
        let bin = binFolders.map(MusicCatalog.quote).joined(separator: ", ")
        return """
            tell application id "com.apple.Notes"
                set epoch to current date
                set year of epoch to 1970
                set month of epoch to 1
                set day of epoch to 1
                set time of epoch to 0
                set gmtShift to time to GMT
                set out to ""
                repeat with anAccount in accounts
                    repeat with aFolder in folders of anAccount
                        set folderName to name of aFolder
                        if folderName is not in {\(bin)} then
                            set ids to id of notes of aFolder
                            set titles to name of notes of aFolder
                            set changes to modification date of notes of aFolder
                            repeat with i from 1 to count of ids
                                set out to out & (item i of ids) & tab & (item i of titles) & tab & folderName & tab & ((item i of changes) - epoch - gmtShift) & linefeed
                            end repeat
                        end if
                    end repeat
                end repeat
                return out
            end tell
            """
    }

    /// Newest first.
    public static func parse(rows output: String) -> [AppleNote] {
        output.split(whereSeparator: \.isNewline).compactMap { line -> AppleNote? in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
            guard fields.count >= 4, !fields[0].isEmpty,
                let seconds = Double(fields[3].replacingOccurrences(of: ",", with: "."))
            else { return nil }
            return AppleNote(
                id: String(fields[0]), name: String(fields[1]), folder: String(fields[2]),
                modified: Date(timeIntervalSince1970: seconds))
        }
        .sorted { $0.modified > $1.modified }
    }

    public static func bodyScript(id: String) -> String {
        "tell application id \"com.apple.Notes\" to get body of note id \(MusicCatalog.quote(id))"
    }

    /// Attachments, so a body with one can't be written back without losing it.
    public static func attachmentsScript(id: String) -> String {
        "tell application id \"com.apple.Notes\" to count attachments of note id \(MusicCatalog.quote(id))"
    }

    public static func saveScript(id: String, html: String) -> String {
        "tell application id \"com.apple.Notes\" to set body of note id \(MusicCatalog.quote(id)) to \(MusicCatalog.quote(html))"
    }

    /// New notes go to the default account's default folder; the script answers the new id.
    public static func createScript(html: String) -> String {
        """
        tell application id "com.apple.Notes"
            set newNote to make new note at default folder of default account with properties {body:\(MusicCatalog.quote(html))}
            return id of newNote
        end tell
        """
    }

    /// Notes keeps deleted notes in its bin for 30 days.
    public static func deleteScript(id: String) -> String {
        "tell application id \"com.apple.Notes\" to delete note id \(MusicCatalog.quote(id))"
    }

    /// Tables, pictures and drawings have no rich-text form here; such a note stays read-only.
    public static func canEdit(html: String) -> Bool {
        let lower = html.lowercased()
        return !["<img", "<table", "<object", "<iframe"].contains { lower.contains($0) }
    }

    /// The note with its first line, which Notes shows as its name, replaced.
    public static func renamed(_ text: NSAttributedString, to name: String) -> NSAttributedString {
        let result = NSMutableAttributedString(attributedString: text)
        let string = result.string as NSString
        var first = string.paragraphRange(for: NSRange(location: 0, length: 0))
        if first.length > 0, string.character(at: NSMaxRange(first) - 1) == 10 { first.length -= 1 }
        let attributes: [NSAttributedString.Key: Any] =
            result.length > 0
            ? result.attributes(at: 0, effectiveRange: nil) : [.font: Style.title.font]
        result.replaceCharacters(
            in: first, with: NSAttributedString(string: name, attributes: attributes))
        return result
    }

    /// The first line, as Notes names a note.
    public static func name(of text: NSAttributedString) -> String {
        let line =
            text.string.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? ""
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "New Note" : trimmed
    }

    // MARK: Rich text

    /// The sizes of Notes' paragraph styles that survive its HTML: smaller headings come back
    /// as plain bold text.
    public enum Style: CaseIterable, Sendable {
        case title, heading, body

        public var size: CGFloat {
            switch self {
            case .title: 24
            case .heading: 18
            case .body: 13
            }
        }

        public var font: NSFont {
            self == .body
                ? .systemFont(ofSize: size) : .systemFont(ofSize: size, weight: .bold)
        }

        /// The style a font size belongs to.
        public init(size: CGFloat) {
            self =
                size >= 21 ? .title : size >= 16.5 ? .heading : .body
        }
    }

    /// The note as rich text in the system font, with no colours: the editor paints it.
    /// `NSAttributedString` reads HTML through WebKit, which wants the main thread.
    @MainActor public static func attributed(html: String) -> NSAttributedString {
        let wrapped = "<meta charset=\"utf-8\">" + html
        guard
            let parsed = NSMutableAttributedString(
                html: Data(wrapped.utf8),
                options: [.characterEncoding: String.Encoding.utf8.rawValue],
                documentAttributes: nil)
        else { return NSAttributedString(string: html) }
        let all = NSRange(location: 0, length: parsed.length)
        parsed.removeAttribute(.foregroundColor, range: all)
        parsed.removeAttribute(.backgroundColor, range: all)
        parsed.enumerateAttribute(.font, in: all) { value, range, _ in
            let old = value as? NSFont ?? .systemFont(ofSize: 12)
            // HTML without a size comes in at 12 pt: that is Notes' body text.
            let style = Style(size: old.pointSize)
            let traits = old.fontDescriptor.symbolicTraits
            var font: NSFont =
                traits.contains(.monoSpace)
                ? .monospacedSystemFont(ofSize: Style.body.size, weight: .regular) : style.font
            if traits.contains(.bold) {
                font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
            }
            if traits.contains(.italic) {
                font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
            }
            parsed.addAttribute(.font, value: font, range: range)
        }
        // WebKit ends the text with a newline Notes never had.
        if parsed.string.hasSuffix("\n") {
            parsed.deleteCharacters(in: NSRange(location: parsed.length - 1, length: 1))
        }
        return parsed
    }

    /// Notes' own flavour of HTML: a `div` per line, headings, lists and inline styles.
    public static func html(from text: NSAttributedString) -> String {
        let string = text.string as NSString
        var out = ""
        var openList: String?
        func closeList() {
            if let list = openList { out += "</\(list)>" }
            openList = nil
        }
        string.enumerateSubstrings(
            in: NSRange(location: 0, length: string.length), options: .byParagraphs
        ) { _, range, _, _ in
            let probe = min(range.location, max(text.length - 1, 0))
            let paragraph =
                text.length > 0
                ? text.attribute(.paragraphStyle, at: probe, effectiveRange: nil)
                    as? NSParagraphStyle : nil
            if let list = paragraph?.textLists.first {
                let tag = list.markerFormat == .decimal ? "ol" : "ul"
                if openList != tag {
                    closeList()
                    out += "<\(tag)>"
                    openList = tag
                }
                out += "<li>\(inline(text, in: withoutMarker(string, range)))</li>"
                return
            }
            closeList()
            let style = Style(size: largestFont(text, in: range))
            let content = inline(text, in: range, plainWeight: style != .body)
            // Notes keeps a bold span with a size, its own way of writing headings; it drops
            // `h2` and `h3`.
            if style == .body {
                out += "<div>\(content.isEmpty ? "<br>" : content)</div>"
            } else {
                out +=
                    "<div><b><span style=\"font-size: \(Int(style.size))px\">\(content)</span></b></div>"
            }
        }
        closeList()
        return out
    }

    /// A list line starts with its marker between tabs, `\t•\t`; the HTML list draws its own.
    private static func withoutMarker(_ string: NSString, _ range: NSRange) -> NSRange {
        let line = string.substring(with: range)
        guard let marker = line.range(of: "^\t[^\t]*\t", options: .regularExpression) else {
            return range
        }
        let length = line[marker].utf16.count
        return NSRange(location: range.location + length, length: range.length - length)
    }

    private static func largestFont(_ text: NSAttributedString, in range: NSRange) -> CGFloat {
        guard text.length > 0 else { return Style.body.size }
        guard range.length > 0 else {
            let font = text.attribute(
                .font, at: min(range.location, text.length - 1), effectiveRange: nil)
            return (font as? NSFont)?.pointSize ?? Style.body.size
        }
        var size: CGFloat = 0
        text.enumerateAttribute(.font, in: range) { value, _, _ in
            size = max(size, (value as? NSFont)?.pointSize ?? Style.body.size)
        }
        return size
    }

    /// Bold, italic, underline, strikethrough, monospace and links. In a heading the bold is
    /// the heading's own, so it is left out.
    private static func inline(
        _ text: NSAttributedString, in range: NSRange, plainWeight: Bool = false
    )
        -> String
    {
        var out = ""
        text.enumerateAttributes(in: range) { attributes, run, _ in
            var piece = escape((text.string as NSString).substring(with: run))
            let font = attributes[.font] as? NSFont
            let traits = font?.fontDescriptor.symbolicTraits ?? []
            if traits.contains(.monoSpace) { piece = "<tt>\(piece)</tt>" }
            if traits.contains(.italic) { piece = "<i>\(piece)</i>" }
            if traits.contains(.bold) && !plainWeight { piece = "<b>\(piece)</b>" }
            if (attributes[.underlineStyle] as? Int ?? 0) != 0 { piece = "<u>\(piece)</u>" }
            if (attributes[.strikethroughStyle] as? Int ?? 0) != 0 {
                piece = "<strike>\(piece)</strike>"
            }
            let link = attributes[.link]
            if let url = (link as? URL)?.absoluteString ?? link as? String {
                piece = "<a href=\"\(escape(url))\">\(piece)</a>"
            }
            out += piece
        }
        return out
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
