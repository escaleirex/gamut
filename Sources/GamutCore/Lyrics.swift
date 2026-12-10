import Foundation

/// Time-synced lyrics in the LRC format: `[mm:ss.xx] text`.
public struct Lyrics: Equatable, Sendable {
    /// A word, or a syllable, with the time it is sung; Apple's "Word" and "Syllable" lyrics.
    public struct Word: Equatable, Sendable {
        public let time: TimeInterval
        public let end: TimeInterval
        public let text: String
        /// False inside a split word, like "Phoe" + "nix".
        public let spaceAfter: Bool

        public init(time: TimeInterval, end: TimeInterval, text: String, spaceAfter: Bool = true) {
            self.time = time
            self.end = end
            self.text = text
            self.spaceAfter = spaceAfter
        }

        /// 0 before the word is sung, 1 once it is done.
        public func progress(at position: TimeInterval) -> Double {
            guard end > time else { return position >= time ? 1 : 0 }
            return min(max((position - time) / (end - time), 0), 1)
        }
    }

    public struct Line: Equatable, Sendable {
        public let time: TimeInterval
        public let text: String
        /// Empty when the source only times whole lines.
        public let words: [Word]

        public init(time: TimeInterval, text: String, words: [Word] = []) {
            self.time = time
            self.text = text
            self.words = words
        }
    }

    public let lines: [Line]

    public init(lines: [Line]) {
        self.lines = lines
    }

    /// The same lyrics with an empty line, an interlude, wherever nothing is sung for
    /// `minimum` seconds or more: before the first line and between two lines whose words say
    /// when the first one ends. Line-timed sources mark their breaks with empty lines already.
    public func withInterludes(minimum: TimeInterval = 4) -> Lyrics {
        guard let first = lines.first else { return self }
        var result: [Line] = []
        if first.time >= minimum, !first.text.isEmpty { result.append(Line(time: 0, text: "")) }
        for (index, line) in lines.enumerated() {
            result.append(line)
            guard index + 1 < lines.count, !line.text.isEmpty, let end = line.words.last?.end
            else { continue }
            if lines[index + 1].time - end >= minimum { result.append(Line(time: end, text: "")) }
        }
        return Lyrics(lines: result)
    }

    /// Where an interlude (an empty line) is, 0...1, at `position`: it ends when the next line
    /// starts.
    public func interludeProgress(_ index: Int, at position: TimeInterval) -> Double {
        let start = lines[index].time
        let end = index + 1 < lines.count ? lines[index + 1].time : start + 4
        return min(max((position - start) / max(end - start, 0.1), 0), 1)
    }

    /// True when at least one line is timed word by word.
    public var hasWords: Bool { lines.contains { !$0.words.isEmpty } }

    /// Nil when the text has no timed lines, e.g. plain lyrics.
    public init?(lrc: String) {
        var lines: [Line] = []
        for raw in lrc.split(separator: "\n") {
            var rest = Substring(raw)
            var times: [TimeInterval] = []
            // A line can carry several timestamps when it repeats, like a chorus.
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                guard let time = Self.seconds(tag) else { break }
                times.append(time)
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            lines += times.map { Line(time: $0, text: text) }
        }
        guard !lines.isEmpty else { return nil }
        self.lines = lines.sorted { $0.time < $1.time }
    }

    /// The line being sung at `position`, or nil before the first one and during breaks.
    public func line(at position: TimeInterval) -> String? {
        guard let current = lines.last(where: { $0.time <= position }), !current.text.isEmpty
        else { return nil }
        return current.text
    }

    /// Index of the line being sung at `position`; nil before the first one.
    public func index(at position: TimeInterval) -> Int? {
        lines.lastIndex { $0.time <= position }
    }

    /// `mm:ss.xx`; metadata tags like `ar: Artist` don't parse.
    private static func seconds(_ tag: Substring) -> TimeInterval? {
        let parts = tag.split(separator: ":")
        guard parts.count == 2, let minutes = Double(parts[0]), let seconds = Double(parts[1])
        else { return nil }
        return minutes * 60 + seconds
    }
}

/// Apple Music's lyrics as TTML, through Cider's proxy of the Apple Music API: line timing for
/// most songs, word or syllable timing for many.
public enum AppleLyrics {
    public static func path(songID: String, storefront: String) -> String {
        "/v1/catalog/\(storefront)/songs/\(songID)/syllable-lyrics"
    }

    /// The reply of `amapi/run-v3`: `{"data":{"data":[{"attributes":{"ttml":"…"}}]}}`.
    public static func lyrics(amapi data: Data) -> Lyrics? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
            let rows = (root["data"] as? [String: Any])?["data"] as? [[String: Any]],
            let ttml = (rows.first?["attributes"] as? [String: Any])?["ttml"] as? String
        else { return nil }
        return TTML.lyrics(from: ttml)
    }
}

/// Reads `<p begin>` lines and the `<span begin end>` words inside them. Background vocals
/// (`ttm:role="x-bg"`) are left out: they would crowd the line.
enum TTML {
    static func lyrics(from ttml: String) -> Lyrics? {
        let reader = Reader()
        let parser = XMLParser(data: Data(ttml.utf8))
        parser.delegate = reader
        guard parser.parse(), !reader.lines.isEmpty else { return nil }
        return Lyrics(lines: reader.lines.sorted { $0.time < $1.time })
    }

    /// `1:02.706`, `46.220`, `6.728s` or `1:02:03.5`.
    static func clock(_ text: String?) -> TimeInterval? {
        guard var text else { return nil }
        if text.hasSuffix("s") { text.removeLast() }
        var total = 0.0
        for part in text.split(separator: ":", omittingEmptySubsequences: false) {
            guard let value = Double(part) else { return nil }
            total = total * 60 + value
        }
        return total
    }

    private final class Reader: NSObject, XMLParserDelegate {
        var lines: [Lyrics.Line] = []
        private var inLine = false
        private var begin: TimeInterval?
        private var text = ""
        private var words: [(begin: TimeInterval?, end: TimeInterval?, text: String, space: Bool)] =
            []
        private var spanDepth = 0
        private var backgroundDepth = 0
        private var wordBegin: TimeInterval?
        private var wordEnd: TimeInterval?
        private var wordText = ""

        func parser(
            _ parser: XMLParser, didStartElement element: String, namespaceURI: String?,
            qualifiedName: String?, attributes: [String: String] = [:]
        ) {
            if element == "p" {
                inLine = true
                begin = TTML.clock(attributes["begin"])
                text = ""
                words = []
            } else if element == "span", inLine {
                if backgroundDepth > 0 || attributes["ttm:role"] == "x-bg" {
                    backgroundDepth += 1
                } else {
                    spanDepth += 1
                    if spanDepth == 1 {
                        wordBegin = TTML.clock(attributes["begin"])
                        wordEnd = TTML.clock(attributes["end"])
                        wordText = ""
                    }
                }
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            guard inLine, backgroundDepth == 0 else { return }
            if spanDepth > 0 {
                wordText += string
            } else {
                text += string
                if !words.isEmpty, string.contains(where: \.isWhitespace) {
                    words[words.count - 1].space = true
                }
            }
        }

        func parser(
            _ parser: XMLParser, didEndElement element: String, namespaceURI: String?,
            qualifiedName: String?
        ) {
            if element == "span", inLine {
                if backgroundDepth > 0 {
                    backgroundDepth -= 1
                } else {
                    spanDepth -= 1
                    if spanDepth == 0 {
                        let word = wordText.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !word.isEmpty {
                            words.append((wordBegin, wordEnd, word, false))
                            text += word
                        }
                    }
                }
            } else if element == "p", inLine {
                inLine = false
                guard let begin else { return }
                let line = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                let timed = words.compactMap { word -> Lyrics.Word? in
                    guard let start = word.begin, let end = word.end else { return nil }
                    return Lyrics.Word(
                        time: start, end: end, text: word.text, spaceAfter: word.space)
                }
                lines.append(
                    Lyrics.Line(
                        time: begin, text: line, words: timed.count == words.count ? timed : []))
            }
        }
    }
}

/// lrclib.net: a free, open lyrics database with synced lyrics and no API key.
public enum LRCLib {
    public static func url(for track: NowPlaying) -> URL? {
        var components = URLComponents(string: "https://lrclib.net/api/get")
        var items = [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: track.artist),
        ]
        if !track.album.isEmpty {
            items.append(URLQueryItem(name: "album_name", value: track.album))
        }
        // The duration narrows the match to the right recording.
        if track.duration > 0 {
            items.append(
                URLQueryItem(name: "duration", value: String(Int(track.duration.rounded()))))
        }
        components?.queryItems = items
        return components?.url
    }

    private struct Response: Decodable {
        let syncedLyrics: String?
    }

    public static func lyrics(from data: Data) -> Lyrics? {
        guard let synced = (try? JSONDecoder().decode(Response.self, from: data))?.syncedLyrics
        else { return nil }
        return Lyrics(lrc: synced)
    }
}
