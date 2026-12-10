import AppKit
import GamutCore

/// Searches and lists recents in Cider, the Music app and Spotify, and starts what you pick.
@MainActor
final class MusicBrowser {
    private let model: NotchModel
    private var storefront: String?
    private var pending: Task<Void, Never>?
    private let queue = DispatchQueue(label: "gamut.music-browser")

    init(model: NotchModel) {
        self.model = model
        model.onMusicQuery = { [weak self] in self?.refresh() }
        model.onMusicPlay = { [weak self] in self?.play($0) }
        model.onQueueRefresh = { [weak self] in self?.refreshQueue() }
        model.onQueueJump = { [weak self] in self?.jump(to: $0) }
    }

    func refresh() {
        pending?.cancel()
        let source = model.musicSource
        let query = model.musicQuery.trimmingCharacters(in: .whitespaces)
        model.musicNote = nil
        pending = Task {
            // Typing fires this on every key; only the last pause becomes a request.
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            model.musicBusy = true
            let items = await load(source, query: query)
            guard !Task.isCancelled else { return }
            model.musicBusy = false
            if query.isEmpty { model.musicRecents = items } else { model.musicResults = items }
        }
    }

    private func isRunning(_ source: MusicSource) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: source.bundleID).isEmpty
    }

    private func load(_ source: MusicSource, query: String) async -> [MusicItem] {
        guard isRunning(source) else {
            model.musicNote = "Open \(source.name) to browse it."
            return []
        }
        switch source {
        case .cider: return await loadCider(query)
        case .appleMusic: return await loadMusicApp(query)
        case .spotify: return loadSpotify(query)
        }
    }

    // MARK: Cider

    private func amapi(_ path: String) async -> Data? {
        guard let request = CiderPlayback.amapiRequest(path: path, token: model.settings.ciderToken)
        else {
            model.musicNote = "Add Cider's token in Settings → Music."
            return nil
        }
        return try? await URLSession.shared.data(for: request).0
    }

    private func loadCider(_ query: String) async -> [MusicItem] {
        if storefront == nil, let data = await amapi(MusicCatalog.storefrontPath) {
            storefront = MusicCatalog.parse(storefront: data)
        }
        let path =
            query.isEmpty
            ? MusicCatalog.recentlyPlayedPath
            : MusicCatalog.searchPath(query, storefront: storefront ?? "us")
        guard let data = await amapi(path) else {
            if model.musicNote == nil { model.musicNote = "Cider didn't answer." }
            return []
        }
        let items = MusicCatalog.parse(amapi: data)
        if items.isEmpty { model.musicNote = MusicCatalog.errorDetail(amapi: data) }
        return items
    }

    // MARK: Music app

    private func loadMusicApp(_ query: String) async -> [MusicItem] {
        let source =
            query.isEmpty
            ? Self.recentsScript : Self.searchScript(MusicCatalog.quote(query))
        let output = await script(source)
        guard query.isEmpty else { return MusicCatalog.parse(rows: output) }
        // Recents lead with when each song was played; the newest 20 come first.
        let rows = output.split(whereSeparator: \.isNewline).compactMap {
            line -> (Double, String)? in
            guard let tab = line.firstIndex(of: "\t"), let when = Double(line[..<tab]) else {
                return nil
            }
            return (when, String(line[line.index(after: tab)...]))
        }
        return MusicCatalog.parse(
            rows: rows.sorted { $0.0 > $1.0 }.prefix(20).map(\.1).joined(separator: "\n"))
    }

    private static let recentsScript = """
        tell application id "com.apple.Music"
            set epoch to current date
            set year of epoch to 1970
            set month of epoch to 1
            set day of epoch to 1
            set time of epoch to 0
            set out to ""
            try
                set recent to (tracks of library playlist 1 whose played date > ((current date) - 90 * days))
                set whens to played date of recent
                set ids to persistent ID of recent
                set titles to name of recent
                set performers to artist of recent
                repeat with i from 1 to count of ids
                    set out to out & ((item i of whens) - epoch) & tab & "song" & tab & (item i of ids) & tab & (item i of titles) & tab & (item i of performers) & linefeed
                end repeat
            end try
            return out
        end tell
        """

    private static func searchScript(_ term: String) -> String {
        """
        tell application id "com.apple.Music"
            set out to ""
            try
                set hits to search library playlist 1 for \(term) only all
                set n to count of hits
                if n > 12 then set n to 12
                repeat with i from 1 to n
                    set t to item i of hits
                    set out to out & "song" & tab & (persistent ID of t) & tab & (name of t) & tab & (artist of t) & linefeed
                end repeat
            end try
            try
                repeat with p in (every user playlist whose name contains \(term))
                    set out to out & "playlist" & tab & (name of p) & tab & (name of p) & tab & "Playlist" & linefeed
                end repeat
            end try
            return out
        end tell
        """
    }

    private func script(_ source: String) async -> String {
        await withCheckedContinuation { continuation in
            queue.async {
                var error: NSDictionary?
                let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
                continuation.resume(returning: result?.stringValue ?? "")
            }
        }
    }

    // MARK: Spotify

    /// Spotify offers no search without signing in, so a pasted link plays and anything else
    /// opens Spotify's own search.
    private func loadSpotify(_ query: String) -> [MusicItem] {
        if query.isEmpty {
            model.musicNote = "Paste a Spotify link to play it, or type to search in Spotify."
            return []
        }
        if let uri = MusicCatalog.spotifyURI(from: query) {
            let type = uri.split(separator: ":")[1]
            return [MusicItem(kind: .song, id: uri, title: "Play this \(type)", subtitle: uri)]
        }
        return [
            MusicItem(
                kind: .song, id: "spotify:search:\(query)", title: "Search “\(query)” in Spotify",
                subtitle: "Opens Spotify's own search")
        ]
    }

    // MARK: Queue

    func refreshQueue() {
        switch model.nowPlaying?.bundleID {
        case CiderPlayback.bundleID: refreshCiderQueue()
        case MusicSource.appleMusic.bundleID:
            Task {
                let items = MusicCatalog.parse(rows: await script(Self.queueScript))
                model.musicQueue = items
                model.musicQueueCurrent = items.isEmpty ? nil : 0
            }
        default: break
        }
    }

    private func refreshCiderQueue() {
        guard let request = CiderPlayback.request("queue", token: model.settings.ciderToken)
        else { return }
        Task {
            guard let (data, _) = try? await URLSession.shared.data(for: request) else { return }
            let items = MusicCatalog.parse(queue: data)
            model.musicQueue = items
            let id = model.nowPlaying?.trackURI
            model.musicQueueCurrent = items.firstIndex { $0.id == id }
        }
    }

    func jump(to index: Int) {
        switch model.nowPlaying?.bundleID {
        case CiderPlayback.bundleID:
            guard
                let request = CiderPlayback.jumpRequest(
                    index: index, token: model.settings.ciderToken)
            else { return }
            Task {
                _ = try? await URLSession.shared.data(for: request)
                try? await Task.sleep(for: .milliseconds(400))
                refreshQueue()
            }
        case MusicSource.appleMusic.bundleID:
            guard model.musicQueue.indices.contains(index),
                let position = Int(model.musicQueue[index].id)
            else { return }
            Task {
                _ = await script(
                    "tell application id \"com.apple.Music\" to play track \(position) of current playlist"
                )
                try? await Task.sleep(for: .milliseconds(400))
                refreshQueue()
            }
        default: break
        }
    }

    /// The rest of the playlist the Music app is playing from, starting at the current track.
    /// Rows are `song \t position \t title \t artist`, like the other scripts.
    private static let queueScript = """
        tell application id "com.apple.Music"
            set out to ""
            try
                set total to count of tracks of current playlist
                set startAt to index of current track
                set endAt to startAt + 59
                if endAt > total then set endAt to total
                set slice to tracks startAt thru endAt of current playlist
                set titles to name of slice
                set performers to artist of slice
                repeat with i from 1 to count of titles
                    set out to out & "song" & tab & (startAt + i - 1) & tab & (item i of titles) & tab & (item i of performers) & linefeed
                end repeat
            end try
            return out
        end tell
        """

    // MARK: Playing

    func play(_ item: MusicItem) {
        let source = model.musicSource
        Task {
            switch source {
            case .cider:
                if let request = CiderPlayback.playRequest(
                    type: item.apiType, id: item.id, token: model.settings.ciderToken)
                {
                    _ = try? await URLSession.shared.data(for: request)
                }
            case .appleMusic:
                let target =
                    item.kind == .playlist
                    ? "user playlist \(MusicCatalog.quote(item.id))"
                    : "(first track of library playlist 1 whose persistent ID is \(MusicCatalog.quote(item.id)))"
                _ = await script("tell application id \"com.apple.Music\" to play \(target)")
            case .spotify:
                if item.id.hasPrefix("spotify:search:") {
                    let term = String(item.id.dropFirst("spotify:search:".count))
                    let encoded = term.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
                    if let url = URL(string: "spotify:search:\(encoded ?? term)") {
                        NSWorkspace.shared.open(url)
                    }
                } else {
                    _ = await script(
                        "tell application id \"com.spotify.client\" to play track \(MusicCatalog.quote(item.id))"
                    )
                }
            }
            model.musicBrowserOpen = false
        }
    }
}
