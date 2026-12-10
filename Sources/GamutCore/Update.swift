import Foundation

/// Reading GitHub's "latest release" answer and deciding whether it is newer than this app.
public enum Update {
    public struct Release: Equatable, Sendable {
        public let version: String
        public let download: URL
        /// The release's description on GitHub, as written in the changelog.
        public let notes: String
    }

    /// The description of a release answer, trimmed; empty when it has none.
    public static func notes(fromRelease data: Data) -> String {
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        return (root?["body"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    /// `v1.10.0` is newer than `1.9.3`; missing parts count as zero.
    public static func isNewer(_ remote: String, than local: String) -> Bool {
        let a = parts(remote)
        let b = parts(local)
        for index in 0..<max(a.count, b.count) {
            let (x, y) = (index < a.count ? a[index] : 0, index < b.count ? b[index] : 0)
            if x != y { return x > y }
        }
        return false
    }

    private static func parts(_ version: String) -> [Int] {
        version.drop { $0 == "v" || $0 == "V" }.split(separator: ".").map {
            Int($0.prefix { $0.isNumber }) ?? 0
        }
    }

    /// The tag and the `Gamut-<version>.zip` asset of a release; nil for drafts, prereleases
    /// and releases without one.
    public static func release(fromLatest data: Data) -> Release? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            root["draft"] as? Bool != true, root["prerelease"] as? Bool != true,
            let tag = root["tag_name"] as? String,
            let assets = root["assets"] as? [[String: Any]]
        else { return nil }
        let zip = assets.first {
            ($0["name"] as? String).map { $0.hasPrefix("Gamut-") && $0.hasSuffix(".zip") } ?? false
        }
        guard let link = zip?["browser_download_url"] as? String, let url = URL(string: link),
            url.scheme == "https"
        else { return nil }
        return Release(
            version: tag.drop { $0 == "v" }.description, download: url,
            notes: notes(fromRelease: data))
    }
}
