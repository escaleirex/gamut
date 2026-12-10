import Foundation

/// Cider's local REST API (Settings → Connectivity): the playback calls Gamut uses.
public enum CiderPlayback {
    public static let bundleID = "sh.cider.genten.mac"
    static let base = "http://localhost:10767/api/v1/playback"

    /// The token goes in `apptoken`, with no `Bearer` prefix.
    public static func request(_ path: String, token: String, post: Bool = false) -> URLRequest? {
        guard !token.isEmpty, let url = URL(string: "\(base)/\(path)") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 2)
        request.httpMethod = post ? "POST" : "GET"
        request.setValue(token, forHTTPHeaderField: "apptoken")
        if post {
            // Without a JSON body Cider answers 415 and ignores the command.
            request.setValue("application/json", forHTTPHeaderField: "content-type")
            request.httpBody = Data("{}".utf8)
        }
        return request
    }

    /// Apple Music API calls through Cider: search and what you played lately.
    public static func amapiRequest(path: String, token: String) -> URLRequest? {
        guard !token.isEmpty, let url = URL(string: "http://localhost:10767/api/v1/amapi/run-v3"),
            let body = try? JSONSerialization.data(withJSONObject: ["path": path])
        else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.httpMethod = "POST"
        request.setValue(token, forHTTPHeaderField: "apptoken")
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = body
        return request
    }

    /// Moves the playhead; Cider takes the position in seconds.
    public static func seekRequest(seconds: TimeInterval, token: String) -> URLRequest? {
        jsonPost("seek", ["position": seconds], token: token)
    }

    /// Jumps to a track of the queue, by its position in `/queue`.
    public static func jumpRequest(index: Int, token: String) -> URLRequest? {
        jsonPost("queue/change-to-index", ["index": index], token: token)
    }

    private static func jsonPost(_ path: String, _ body: [String: Any], token: String)
        -> URLRequest?
    {
        guard var request = request(path, token: token, post: true),
            let data = try? JSONSerialization.data(withJSONObject: body)
        else { return nil }
        request.httpBody = data
        return request
    }

    /// Starts a song, album, playlist or station.
    public static func playRequest(type: String, id: String, token: String) -> URLRequest? {
        guard var request = request("play-item", token: token, post: true),
            let body = try? JSONSerialization.data(withJSONObject: ["type": type, "id": id])
        else { return nil }
        request.httpBody = body
        return request
    }

    private struct Response: Decodable {
        struct Info: Decodable {
            let name: String
            let artistName: String?
            let albumName: String?
            let durationInMillis: Double?
            let currentPlaybackTime: Double?
            let artwork: Artwork?
            let playParams: PlayParams?
        }
        struct Artwork: Decodable { let url: String? }
        struct PlayParams: Decodable { let id: String? }
        let info: Info?
    }

    /// The track from `/now-playing`; nil when Cider has no current item.
    public static func parse(nowPlaying data: Data, isPlaying: Bool, sampledAt: Date) -> NowPlaying?
    {
        guard let info = (try? JSONDecoder().decode(Response.self, from: data))?.info,
            !info.name.isEmpty
        else { return nil }
        return NowPlaying(
            title: info.name, artist: info.artistName ?? "", album: info.albumName ?? "",
            duration: (info.durationInMillis ?? 0) / 1000,
            // Cider reports whole-second ticks, so the true position is half a second ahead on average.
            elapsed: info.currentPlaybackTime.map { $0 + 0.5 } ?? 0,
            sampledAt: sampledAt, isPlaying: isPlaying, bundleID: bundleID,
            artworkURL: info.artwork?.url.flatMap(URL.init(string:)).flatMap {
                $0.scheme == "https" ? $0 : nil
            },
            trackURI: info.playParams?.id)
    }

    /// `/is-playing` answers `{"status": "ok", "is_playing": true}`.
    public static func parse(isPlaying data: Data) -> Bool {
        struct Response: Decodable {
            let isPlaying: Bool?
            enum CodingKeys: String, CodingKey { case isPlaying = "is_playing" }
        }
        return (try? JSONDecoder().decode(Response.self, from: data))?.isPlaying ?? false
    }
}
