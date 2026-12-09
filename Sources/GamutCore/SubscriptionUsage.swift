import Foundation

/// How much of a subscription's rate limit is used, as the provider last reported it. T3 Code
/// logs every `rate_limit_event` the Claude Agent SDK receives, so Gamut reads the numbers from
/// there instead of asking Anthropic with the user's credentials.
public struct UsageWindow: Equatable, Sendable {
    /// `five_hour`, `seven_day`, ...
    public let key: String
    /// 0...1 of the window's allowance.
    public let utilization: Double
    public let resetsAt: Date

    public init(key: String, utilization: Double, resetsAt: Date) {
        self.key = key
        self.utilization = utilization
        self.resetsAt = resetsAt
    }

    public var title: String {
        switch key {
        case "five_hour": "5-hour"
        case "seven_day": "Weekly"
        default:
            key.replacingOccurrences(of: "seven_day_", with: "weekly ")
                .replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    /// A window that reset since the report is empty again, whatever the report said.
    public func isExpired(at now: Date) -> Bool { resetsAt <= now }

    public func used(at now: Date) -> Double {
        isExpired(at: now) ? 0 : min(max(utilization, 0), 1)
    }

    /// What is left of the allowance: the number the app shows.
    public func remaining(at now: Date) -> Double { 1 - used(at: now) }
}

public struct AccountUsage: Equatable, Sendable, Identifiable {
    /// The provider instance in T3 Code, such as `claudeAgent`.
    public let id: String
    public let windows: [UsageWindow]
    public let asOf: Date

    public init(id: String, windows: [UsageWindow], asOf: Date) {
        self.id = id
        self.windows = windows
        self.asOf = asOf
    }

}

public enum SubscriptionUsage {
    private static let marker = "\"rate_limit_event\""
    private static let order = ["five_hour": 0, "seven_day": 1]

    /// One line of a T3 Code provider log: `[timestamp] NTIVE: {json}`.
    public static func parse(line: String) -> AccountUsage? {
        guard line.contains(marker), let start = line.firstIndex(of: "{"),
            let object = try? JSONSerialization.jsonObject(with: Data(line[start...].utf8))
                as? [String: Any],
            let event = object["event"] as? [String: Any],
            let payload = event["payload"] as? [String: Any],
            payload["type"] as? String == "rate_limit_event",
            let info = payload["rate_limit_info"] as? [String: Any],
            let raw = info["unifiedWindows"] as? [String: Any]
        else { return nil }
        let windows = raw.compactMap { key, value -> UsageWindow? in
            guard let window = value as? [String: Any],
                let used = (window["utilization"] as? NSNumber)?.doubleValue,
                let reset = (window["resetsAt"] as? NSNumber)?.doubleValue
            else { return nil }
            return UsageWindow(
                key: key, utilization: used, resetsAt: Date(timeIntervalSince1970: reset))
        }
        .sorted { (order[$0.key] ?? 9, $0.key) < (order[$1.key] ?? 9, $1.key) }
        guard !windows.isEmpty,
            let stamp = (payload["written_at"] ?? object["written_at"]) as? String
                ?? timestamp(of: line),
            let asOf = try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(stamp)
        else { return nil }
        return AccountUsage(id: instance(in: object) ?? "claudeAgent", windows: windows, asOf: asOf)
    }

    private static func timestamp(of line: String) -> String? {
        guard line.hasPrefix("["), let end = line.firstIndex(of: "]") else { return nil }
        return String(line[line.index(after: line.startIndex)..<end])
    }

    /// `provider-session:provider-instance:<id>:thread:...`
    private static func instance(in object: [String: Any]) -> String? {
        guard let session = object["providerSessionId"] as? String,
            let range = session.range(of: "provider-instance:")
        else { return object["provider"] as? String }
        return session[range.upperBound...].split(separator: ":").first.map(String.init)
    }
}

/// Finds the newest report per account in T3 Code's provider logs.
public struct SubscriptionUsageScanner: Sendable {
    private let directory: URL
    /// Only the end of a log is read: reports arrive with every turn, and logs reach 100 MB.
    private let tailBytes: UInt64
    /// A report older than the longest window says nothing about now.
    private let maxAge: TimeInterval
    private var cache: [URL: (modified: Date, size: UInt64, accounts: [String: AccountUsage])] = [:]

    public init(
        directory: URL, tailBytes: UInt64 = 4 << 20, maxAge: TimeInterval = 8 * 24 * 3600
    ) {
        self.directory = directory
        self.tailBytes = tailBytes
        self.maxAge = maxAge
    }

    public mutating func scan(now: Date = Date()) -> [AccountUsage] {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        let files =
            ((try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: keys)) ?? [])
            .filter { $0.pathExtension == "log" }
            .compactMap { url -> (URL, Date, UInt64)? in
                guard let values = try? url.resourceValues(forKeys: Set(keys)),
                    let modified = values.contentModificationDate,
                    now.timeIntervalSince(modified) < maxAge
                else { return nil }
                return (url, modified, UInt64(values.fileSize ?? 0))
            }
            .sorted { $0.1 > $1.1 }
        var newest: [String: AccountUsage] = [:]
        for (url, modified, size) in files {
            // Newer logs come first; once every account's report is newer than this file, stop.
            if let oldest = newest.values.map(\.asOf).min(), oldest > modified { break }
            if cache[url]?.modified != modified || cache[url]?.size != size {
                cache[url] = (modified, size, Self.latest(in: url, tailBytes: tailBytes))
            }
            for (id, usage) in cache[url]?.accounts ?? [:]
            where usage.asOf > newest[id]?.asOf ?? .distantPast {
                newest[id] = usage
            }
        }
        return newest.values.sorted { $0.id < $1.id }
    }

    private static func latest(in url: URL, tailBytes: UInt64) -> [String: AccountUsage] {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [:] }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        try? handle.seek(toOffset: size > tailBytes ? size - tailBytes : 0)
        let text = String(decoding: (try? handle.readToEnd()) ?? Data(), as: UTF8.self)
        var found: [String: AccountUsage] = [:]
        for line in text.split(separator: "\n").reversed() {
            guard let usage = SubscriptionUsage.parse(line: String(line)),
                usage.asOf > found[usage.id]?.asOf ?? .distantPast
            else { continue }
            found[usage.id] = usage
        }
        return found
    }
}
