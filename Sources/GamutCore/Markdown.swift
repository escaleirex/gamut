import Foundation

/// One block of a chat message, in the order it is shown.
public enum MarkdownBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case bullet(indent: Int, text: String)
    case numbered(Int, indent: Int, text: String)
    case quote(String)
    case code(String)
    case rule
}

/// The little markdown chat messages use: blocks are parsed here, inline styling is left to
/// `AttributedString`. Nothing is fetched or executed, and only http(s) links stay clickable.
public enum Markdown {
    public static func blocks(_ text: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var quote: [String] = []
        var table: [String] = []
        var code: [String]?

        func flush() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))) }
            if !quote.isEmpty { blocks.append(.quote(quote.joined(separator: "\n"))) }
            // Tables stay as aligned monospaced text rather than a grid.
            if !table.isEmpty { blocks.append(.code(table.joined(separator: "\n"))) }
            paragraph = []
            quote = []
            table = []
        }

        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if code != nil {
                if trimmed.hasPrefix("```") {
                    blocks.append(.code(code!.joined(separator: "\n")))
                    code = nil
                } else {
                    code!.append(line)
                }
                continue
            }
            if trimmed.hasPrefix("```") {
                flush()
                code = []
            } else if trimmed.isEmpty {
                flush()
            } else if let heading = match(#"^(#{1,6})\s+(.*)$"#, trimmed) {
                flush()
                blocks.append(.heading(level: heading[0].count, text: heading[1]))
            } else if match(#"^([-*_])(\s*\1){2,}$"#, trimmed) != nil {
                flush()
                blocks.append(.rule)
            } else if let item = match(#"^(\s*)[-*+]\s+(.*)$"#, line) {
                flush()
                blocks.append(.bullet(indent: item[0].count / 2, text: item[1]))
            } else if let item = match(#"^(\s*)(\d+)[.)]\s+(.*)$"#, line) {
                flush()
                blocks.append(
                    .numbered(Int(item[1]) ?? 1, indent: item[0].count / 2, text: item[2]))
            } else if let item = match(#"^>\s?(.*)$"#, trimmed) {
                if quote.isEmpty { flush() }
                quote.append(item[0])
            } else if trimmed.hasPrefix("|") {
                if table.isEmpty { flush() }
                table.append(line)
            } else {
                if !quote.isEmpty || !table.isEmpty { flush() }
                paragraph.append(trimmed)
            }
        }
        // An unterminated fence, as in a message still streaming, shows what has arrived.
        if let code { blocks.append(.code(code.joined(separator: "\n"))) }
        flush()
        return blocks
    }

    /// Inline markdown as styled text. Links to anything but http(s) lose their link.
    public static func attributed(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible)
        var result =
            (try? AttributedString(markdown: normalizeHTML(text), options: options))
            ?? AttributedString(text)
        for run in Array(result.runs) {
            guard let url = run.link else { continue }
            if !["http", "https"].contains(url.scheme?.lowercased()) {
                result[run.range].link = nil
            }
        }
        return result
    }

    private static let htmlRules: [(NSRegularExpression, String)] = [
        (#"<br\s*/?>"#, "\n"), (#"</?(?:b|strong)>"#, "**"), (#"</?(?:i|em)>"#, "*"),
        (#"</?code>"#, "`"), (#"</p>\s*<p>"#, "\n\n"), (#"</?p>"#, ""), (#"<li>"#, "\n- "),
        (#"</li>|</?[uo]l>"#, ""), (#"<a\s+href="([^"]*)"[^>]*>(.*?)</a>"#, "[$2]($1)"),
    ].map {
        // The patterns are literals above.
        (try! NSRegularExpression(pattern: $0.0, options: [.caseInsensitive]), $0.1)
    }

    private static let codeSpan = try! NSRegularExpression(pattern: "`[^`\n]*`")

    /// A few common HTML tags as their markdown form. Any other tag is left as the text it is,
    /// and code spans are untouched, so `Array<Int>` survives.
    static func normalizeHTML(_ text: String) -> String {
        let whole = NSRange(text.startIndex..., in: text)
        var result = ""
        var cursor = 0
        let ns = text as NSString
        func convert(_ range: NSRange) {
            var part = ns.substring(with: range)
            for (rule, template) in htmlRules {
                part = rule.stringByReplacingMatches(
                    in: part, range: NSRange(location: 0, length: (part as NSString).length),
                    withTemplate: template)
            }
            result += part
        }
        for match in codeSpan.matches(in: text, range: whole) {
            convert(NSRange(location: cursor, length: match.range.location - cursor))
            result += ns.substring(with: match.range)
            cursor = match.range.location + match.range.length
        }
        convert(NSRange(location: cursor, length: ns.length - cursor))
        return result
    }

    private static func match(_ pattern: String, _ line: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
            let found = regex.firstMatch(
                in: line, range: NSRange(line.startIndex..., in: line))
        else { return nil }
        return (1..<found.numberOfRanges).map {
            Range(found.range(at: $0), in: line).map { String(line[$0]) } ?? ""
        }
    }
}
