import Foundation

/// The players Gamut can browse and start music in.
public enum MusicSource: String, CaseIterable, Identifiable, Codable, Sendable {
    case cider, appleMusic, spotify

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .cider: "Cider"
        case .appleMusic: "Apple Music"
        case .spotify: "Spotify"
        }
    }

    public var bundleID: String {
        switch self {
        case .cider: CiderPlayback.bundleID
        case .appleMusic: "com.apple.Music"
        case .spotify: "com.spotify.client"
        }
    }

    public init?(bundleID: String) {
        guard let source = Self.allCases.first(where: { $0.bundleID == bundleID }) else {
            return nil
        }
        self = source
    }
}

/// Something you can start playing: a song, an album, a single, a playlist or a station.
public struct MusicItem: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable { case song, album, single, playlist, station }

    public let kind: Kind
    /// The catalog id (Cider), a persistent id (Apple Music) or a `spotify:` URI.
    public let id: String
    public let title: String
    public let subtitle: String
    public let artworkURL: URL?

    public init(kind: Kind, id: String, title: String, subtitle: String, artworkURL: URL? = nil) {
        self.kind = kind
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.artworkURL = artworkURL
    }

    /// The type name the Apple Music API and Cider's `play-item` use.
    public var apiType: String {
        switch kind {
        case .song: "songs"
        case .album, .single: "albums"
        case .playlist: "playlists"
        case .station: "stations"
        }
    }
}

public enum MusicCatalog {
    // MARK: Apple Music API, through Cider

    public static func searchPath(_ term: String, storefront: String) -> String {
        let escaped = term.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? term
        return
            "/v1/catalog/\(storefront)/search?term=\(escaped)&types=songs,albums,playlists&limit=8"
    }

    public static let recentlyPlayedPath = "/v1/me/recent/played?limit=20"
    public static let storefrontPath = "/v1/me/storefront"

    /// Cider answers `{"data": {"data": [...]}}` for lists and `{"data": {"results": {...}}}` for
    /// searches, both holding Apple Music API resources.
    public static func parse(amapi data: Data) -> [MusicItem] {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
            let body = root["data"] as? [String: Any]
        else { return [] }
        var resources = body["data"] as? [[String: Any]] ?? []
        if let results = body["results"] as? [String: Any] {
            for key in ["songs", "albums", "playlists"] {
                resources += (results[key] as? [String: Any])?["data"] as? [[String: Any]] ?? []
            }
        }
        return resources.compactMap(item(from:))
    }

    /// What Apple's API objected to, when it answered with an error instead of items.
    public static func errorDetail(amapi data: Data) -> String? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
            let errors = (root["data"] as? [String: Any])?["errors"] as? [[String: Any]]
        else { return nil }
        return errors.first?["detail"] as? String ?? errors.first?["title"] as? String
    }

    // MARK: Animated covers

    /// The song with its album, to learn the album's id.
    public static func songAlbumPath(songID: String, storefront: String) -> String {
        "/v1/catalog/\(storefront)/songs/\(songID)?include=albums"
    }

    public static func parse(albumID data: Data) -> String? {
        let song = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
        let rows = (song?["data"] as? [String: Any])?["data"] as? [[String: Any]]
        let albums = (rows?.first?["relationships"] as? [String: Any])?["albums"] as? [String: Any]
        return ((albums?["data"] as? [[String: Any]])?.first)?["id"] as? String
    }

    /// The album with its motion artwork, when Apple has made one.
    public static func motionCoverPath(albumID: String, storefront: String) -> String {
        "/v1/catalog/\(storefront)/albums/\(albumID)?extend=editorialVideo"
    }

    /// The looping square video (an HLS playlist) of an album's motion artwork.
    public static func parse(motionCover data: Data) -> URL? {
        let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let rows = (root?["data"] as? [String: Any])?["data"] as? [[String: Any]]
        let video =
            ((rows?.first?["attributes"] as? [String: Any])?["editorialVideo"]
            as? [String: Any])?["motionSquareVideo1x1"] as? [String: Any]
        return (video?["video"] as? String).flatMap(URL.init(string:))
    }

    /// Cider's `/queue`: a bare array of catalog resources, in play order.
    public static func parse(queue data: Data) -> [MusicItem] {
        let resources = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]]
        return (resources ?? []).compactMap(item(from:))
    }

    public static func parse(storefront data: Data) -> String? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
            let rows = (root["data"] as? [String: Any])?["data"] as? [[String: Any]]
        else { return nil }
        return rows.first?["id"] as? String
    }

    private static func item(from resource: [String: Any]) -> MusicItem? {
        guard let id = resource["id"] as? String, let type = resource["type"] as? String,
            let attributes = resource["attributes"] as? [String: Any],
            let name = attributes["name"] as? String
        else { return nil }
        let kind: MusicItem.Kind
        switch type {
        case "songs", "library-songs": kind = .song
        case "albums", "library-albums": kind = name.hasSuffix("- Single") ? .single : .album
        case "playlists", "library-playlists": kind = .playlist
        case "stations": kind = .station
        default: return nil
        }
        let subtitle =
            attributes["artistName"] as? String ?? attributes["curatorName"] as? String ?? ""
        let artwork = (attributes["artwork"] as? [String: Any])?["url"] as? String
        return MusicItem(
            kind: kind, id: id,
            title: kind == .single ? String(name.dropLast("- Single".count)).trimmed : name,
            subtitle: subtitle,
            artworkURL: artwork.flatMap {
                URL(string: $0.replacingOccurrences(of: "{w}x{h}", with: "240x240"))
            })
    }

    // MARK: Music app, through AppleScript

    /// Rows of `kind \t id \t title \t subtitle`, one per line, as the Music scripts print them.
    public static func parse(rows output: String) -> [MusicItem] {
        output.split(whereSeparator: \.isNewline).compactMap { line in
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(
                String.init)
            guard fields.count >= 3, let kind = MusicItem.Kind(rawValue: fields[0]) else {
                return nil
            }
            return MusicItem(
                kind: kind, id: fields[1], title: fields[2],
                subtitle: fields.count > 3 ? fields[3] : "")
        }
    }

    /// A string literal for AppleScript source.
    public static func quote(_ text: String) -> String {
        "\""
            + text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    // MARK: Spotify

    /// `spotify:track:ID` from an open.spotify.com link or a URI someone pasted; nil for anything
    /// else, since Spotify offers no search without signing in.
    public static func spotifyURI(from text: String) -> String? {
        let text = text.trimmed
        if text.hasPrefix("spotify:"), text.split(separator: ":").count >= 3 { return text }
        guard let url = URL(string: text), url.host?.hasSuffix("spotify.com") == true else {
            return nil
        }
        let parts = url.pathComponents.filter { $0 != "/" && !$0.hasPrefix("intl-") }
        guard parts.count >= 2,
            ["track", "album", "playlist", "artist", "show", "episode"]
                .contains(parts[0])
        else { return nil }
        return "spotify:\(parts[0]):\(parts[1])"
    }
}

extension String {
    fileprivate var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
