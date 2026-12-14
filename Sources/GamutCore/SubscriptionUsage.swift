import Foundation

/// How much of a subscription's rate limit is used, as the provider last reported it. Claude limits
/// come from T3 Code's provider logs, Codex from `codex app-server`, and Antigravity from `agy`.
public struct UsageWindow: Equatable, Sendable {
    /// `five_hour`, `seven_day`, ...
    public let key: String
    /// Optional explicit title (when the provider names the window directly).
    public let label: String?
    /// Optional model group (e.g. Antigravity's "Gemini Models" vs "Claude and GPT models").
    public let group: String?
    /// 0...1 of the window's allowance.
    public let utilization: Double
    /// When the window resets, or nil when unused / full with no active reset timer.
    public let resetsAt: Date?

    public init(
        key: String, utilization: Double, resetsAt: Date?, label: String? = nil,
        group: String? = nil
    ) {
        self.key = key
        self.label = label
        self.group = group
        self.utilization = utilization
        self.resetsAt = resetsAt
    }

    public var title: String {
        if let label, !label.isEmpty { return label }
        return switch key {
        case "five_hour": "5-hour"
        case "seven_day": "Weekly"
        default:
            key.replacingOccurrences(of: "seven_day_", with: "weekly ")
                .replacingOccurrences(of: "_", with: " ").capitalized
        }
    }

    /// True for the short rolling window shown in the resting island ring.
    public var isFiveHour: Bool { key == "five_hour" || key.hasSuffix("-5h") }

    /// A window that reset since the report is empty again, whatever the report said.
    public func isExpired(at now: Date) -> Bool { resetsAt.map { $0 <= now } ?? false }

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

/// One card in the Usage tab: an account merged across this computer and any linked computers that
/// share the same provider driver and display name.
public struct UsageAccount: Equatable, Sendable, Identifiable {
    public let id: String
    public let instance: ProviderInstance
    public let windows: [UsageWindow]
    public let asOf: Date
    public let isLocal: Bool
    /// Linked computers where a matching account is also active (when `isLocal`), or where this
    /// remote-only account lives (when `!isLocal`).
    public let remoteEnvironments: [String]

    public init(
        id: String, instance: ProviderInstance, windows: [UsageWindow], asOf: Date,
        isLocal: Bool = true, remoteEnvironments: [String] = []
    ) {
        self.id = id
        self.instance = instance
        self.windows = windows
        self.asOf = asOf
        self.isLocal = isLocal
        self.remoteEnvironments = remoteEnvironments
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

    /// JSON-RPC answer of `codex app-server` for `account/rateLimits/read`.
    public static func parseCodex(
        data: Data, id: String = "codex", now: Date = Date()
    ) -> AccountUsage? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let result = root["result"] as? [String: Any]
        else { return nil }
        let limits =
            (result["rateLimits"] as? [String: Any])
            ?? (result["rateLimitsByLimitId"] as? [String: Any]).flatMap {
                ($0["codex"] as? [String: Any]) ?? ($0.values.first as? [String: Any])
            }
        guard let limits else { return nil }
        let windows = ["primary", "secondary"].compactMap { slot -> UsageWindow? in
            guard let raw = limits[slot] as? [String: Any],
                let usedPercent = (raw["usedPercent"] as? NSNumber)?.doubleValue
            else { return nil }
            let mins = (raw["windowDurationMins"] as? NSNumber)?.intValue
            let (key, label) = codexWindowKey(minutes: mins, slot: slot)
            let reset = ((raw["resetsAt"] as? NSNumber)?.doubleValue).map(
                Date.init(timeIntervalSince1970:))
            return UsageWindow(
                key: key, utilization: usedPercent / 100, resetsAt: reset, label: label)
        }
        guard !windows.isEmpty else { return nil }
        return AccountUsage(id: id, windows: windows, asOf: now)
    }

    private static func codexWindowKey(minutes: Int?, slot: String) -> (String, String?) {
        switch minutes {
        case 300: ("five_hour", nil)
        case 10_080: ("seven_day", nil)
        case let value? where value >= 1440 && value % 1440 == 0:
            ("window_\(value)m", "\(value / 1440)-day")
        case let value? where value >= 60 && value % 60 == 0:
            ("window_\(value)m", "\(value / 60)-hour")
        case let value?: ("window_\(value)m", "\(value)m")
        case nil: (slot == "primary" ? "five_hour" : "seven_day", nil)
        }
    }

    /// Output of `agy usage --json`.
    public static func parseAntigravity(
        data: Data, id: String = "antigravity", now: Date = Date()
    ) -> AccountUsage? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let command = root["command"] as? [String: Any],
            let payload = command["data"] as? [String: Any],
            let groups = payload["groups"] as? [[String: Any]]
        else { return nil }
        let bucketOrder = ["5h": 0, "weekly": 1]
        var windows: [UsageWindow] = []
        for group in groups {
            let groupName = (group["name"] as? String)?.trimmingCharacters(in: .whitespaces)
            let buckets = (group["buckets"] as? [[String: Any]]) ?? []
            let parsed = buckets.compactMap { bucket -> (Int, UsageWindow)? in
                guard let key = bucket["id"] as? String,
                    let remaining = (bucket["remaining_fraction"] as? NSNumber)?.doubleValue
                else { return nil }
                let windowKind = bucket["window"] as? String ?? ""
                let label: String =
                    switch windowKind {
                    case "5h": "5-hour"
                    case "weekly": "Weekly"
                    default: (bucket["name"] as? String) ?? windowKind.capitalized
                    }
                let reset = (bucket["reset_time"] as? String).flatMap(parseISO8601)
                let window = UsageWindow(
                    key: key, utilization: 1 - remaining, resetsAt: reset, label: label,
                    group: groupName?.isEmpty == true ? nil : groupName)
                return (bucketOrder[windowKind] ?? 9, window)
            }
            .sorted { $0.0 < $1.0 }
            .map(\.1)
            windows.append(contentsOf: parsed)
        }
        guard !windows.isEmpty else { return nil }
        return AccountUsage(id: id, windows: windows, asOf: now)
    }

    private static func parseISO8601(_ stamp: String) -> Date? {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(stamp))
            ?? (try? Date.ISO8601FormatStyle(includingFractionalSeconds: false).parse(stamp))
    }

    /// Combines local usage reports, silent local accounts, and active remote accounts. Remote
    /// accounts with the same provider driver and display name are folded into the matching local
    /// (or first remote) card instead of duplicating it.
    public static func mergedAccounts(
        reported: [AccountUsage],
        local: [String: ProviderInstance],
        remote: [String: ProviderInstance]
    ) -> [UsageAccount] {
        struct Key: Hashable {
            let driver: String
            let name: String
            init(_ instance: ProviderInstance) {
                driver = instance.driver.lowercased()
                name = instance.name.trimmingCharacters(in: .whitespaces).lowercased()
            }
        }

        var cards: [UsageAccount] = []
        var indexByKey: [Key: Int] = [:]

        func appendLocal(id: String, windows: [UsageWindow], asOf: Date) {
            let instance = T3Providers.instance(id, in: local)
            let key = Key(instance)
            if indexByKey[key] == nil { indexByKey[key] = cards.count }
            cards.append(
                UsageAccount(
                    id: id, instance: instance, windows: windows, asOf: asOf, isLocal: true))
        }

        let seenLocal = Set(reported.map(\.id))
        for usage in reported {
            appendLocal(id: usage.id, windows: usage.windows, asOf: usage.asOf)
        }
        let localSilent = local.values
            .filter { $0.enabled && !seenLocal.contains($0.id) }
            .sorted { ($0.name.lowercased(), $0.id) < ($1.name.lowercased(), $1.id) }
        for instance in localSilent {
            appendLocal(id: instance.id, windows: [], asOf: .distantPast)
        }

        let remoteSorted = remote.values
            .filter(\.enabled)
            .sorted {
                ($0.environment ?? "", $0.name.lowercased(), $0.id)
                    < ($1.environment ?? "", $1.name.lowercased(), $1.id)
            }
        for instance in remoteSorted {
            let key = Key(instance)
            let env = instance.environment
            if let index = indexByKey[key] {
                guard let env, !cards[index].remoteEnvironments.contains(env) else { continue }
                let existing = cards[index]
                cards[index] = UsageAccount(
                    id: existing.id, instance: existing.instance, windows: existing.windows,
                    asOf: existing.asOf, isLocal: existing.isLocal,
                    remoteEnvironments: existing.remoteEnvironments + [env])
            } else {
                indexByKey[key] = cards.count
                cards.append(
                    UsageAccount(
                        id: instance.id, instance: instance, windows: [], asOf: .distantPast,
                        isLocal: false, remoteEnvironments: env.map { [$0] } ?? []))
            }
        }
        return cards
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
