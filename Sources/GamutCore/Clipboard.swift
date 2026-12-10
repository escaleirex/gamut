import Foundation

public enum ClipKind: Sendable {
    case text, link, color, image

    /// What a copied string is: a web link, a `#RRGGBB` color, or plain text.
    public static func of(_ text: String) -> ClipKind {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.range(of: "^#([0-9A-Fa-f]{3}|[0-9A-Fa-f]{6})$", options: .regularExpression)
            != nil
        {
            return .color
        }
        if !trimmed.contains(where: \.isWhitespace), let url = URL(string: trimmed),
            ["http", "https"].contains(url.scheme?.lowercased()), url.host != nil
        {
            return .link
        }
        return .text
    }
}

public struct ClipItem: Identifiable, Equatable, Sendable {
    public let id = UUID()
    public let kind: ClipKind
    /// The copied string; for an image, its pixel size ("640 × 480").
    public let text: String
    public let imageData: Data?
    public var pinned = false
    public let copiedAt = Date()

    public init(text: String) {
        self.kind = ClipKind.of(text)
        self.text = text
        self.imageData = nil
    }

    public init(imageData: Data, caption: String) {
        self.kind = .image
        self.text = caption
        self.imageData = imageData
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.pinned == rhs.pinned
    }
}

/// What was copied lately, newest first. Pinned items stay until unpinned.
public struct ClipboardHistory: Sendable {
    public static let limit = 30
    public private(set) var items: [ClipItem] = []

    public init() {}

    /// A copy that matches an older one moves it to the top instead of repeating it.
    public mutating func add(_ item: ClipItem) {
        var item = item
        if let same = items.firstIndex(where: {
            $0.kind == item.kind && $0.text == item.text && $0.imageData == item.imageData
        }) {
            item.pinned = items[same].pinned
            items.remove(at: same)
        }
        items.insert(item, at: 0)
        while items.count > Self.limit, let drop = items.lastIndex(where: { !$0.pinned }) {
            items.remove(at: drop)
        }
    }

    public mutating func togglePin(_ id: ClipItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].pinned.toggle()
    }

    public mutating func clear() { items.removeAll { !$0.pinned } }

    public func matching(_ query: String) -> [ClipItem] {
        let query = query.trimmingCharacters(in: .whitespaces)
        return query.isEmpty
            ? items : items.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }
}
