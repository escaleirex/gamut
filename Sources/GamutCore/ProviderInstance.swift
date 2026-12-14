import Foundation

/// An agent account as T3 Code knows it: a provider with the name and color the user gave it.
/// Several can share a driver, such as two Claude subscriptions.
public struct ProviderInstance: Equatable, Sendable {
    public let id: String
    /// `claudeAgent`, `codex`, `antigravity`, ...
    public let driver: String
    public let displayName: String?
    /// `#rrggbb` as T3 Code stores it, when the user picked one.
    public let accentColor: String?
    public let enabled: Bool
    /// The linked computer's name when this account lives on another machine; nil for local.
    public let environment: String?

    public init(
        id: String, driver: String, displayName: String? = nil, accentColor: String? = nil,
        enabled: Bool = true, environment: String? = nil
    ) {
        self.id = id
        self.driver = driver
        self.displayName = displayName
        self.accentColor = accentColor
        self.enabled = enabled
        self.environment = environment
    }

    public var name: String { displayName ?? T3Providers.driverName(driver) }

    /// 0xRRGGBB, or nil for anything that isn't a hex color.
    public var accentRGB: UInt32? {
        guard var text = accentColor?.trimmingCharacters(in: .whitespaces), text.hasPrefix("#")
        else { return nil }
        text.removeFirst()
        if text.count == 3 { text = text.map { "\($0)\($0)" }.joined() }
        return text.count == 6 ? UInt32(text, radix: 16) : nil
    }
}

public enum T3Providers {
    public static func driverName(_ driver: String) -> String {
        switch driver {
        case "claudeAgent": "Claude"
        case "codex": "Codex"
        case "antigravity": "Antigravity"
        case "cursor": "Cursor"
        case "opencode": "OpenCode"
        case "grok": "Grok"
        default: driver
        }
    }

    /// `providerInstances` from T3 Code's `settings.json`. An instance that isn't listed there
    /// is one of the built-in ones, whose id is its driver.
    public static func instances(fromSettings data: Data) -> [String: ProviderInstance] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let raw = root["providerInstances"] as? [String: Any]
        else { return [:] }
        var found: [String: ProviderInstance] = [:]
        for (id, value) in raw {
            guard let entry = value as? [String: Any], let driver = entry["driver"] as? String
            else { continue }
            func text(_ key: String) -> String? {
                (entry[key] as? String).map { $0.trimmingCharacters(in: .whitespaces) }
                    .flatMap { $0.isEmpty ? nil : $0 }
            }
            found[id] = ProviderInstance(
                id: id, driver: driver, displayName: text("displayName"),
                accentColor: text("accentColor"), enabled: (entry["enabled"] as? Bool) ?? true)
        }
        return found
    }

    public static func instance(_ id: String, in known: [String: ProviderInstance])
        -> ProviderInstance
    {
        known[id] ?? ProviderInstance(id: id, driver: id)
    }

    /// How T3 Code names an effort in its pickers: `xhigh` reads "Extra High".
    public static func effortLabel(_ effort: String) -> String {
        effort == "xhigh" ? "Extra High" : effort.capitalized
    }

    /// The effort in a run's model options (`[{"id":"effort","value":"high"}]`), if it set one.
    /// Providers name it differently (`effort`, `reasoningEffort`), so any option that says so counts.
    public static func effort(fromOptions json: String) -> String? {
        struct Option: Decodable {
            let id: String
            let value: String?
            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                id = try container.decode(String.self, forKey: .id)
                // Other options hold booleans or numbers.
                value = try? container.decode(String.self, forKey: .value)
            }
            enum CodingKeys: String, CodingKey { case id, value }
        }
        guard let options = try? JSONDecoder().decode([Option].self, from: Data(json.utf8)) else {
            return nil
        }
        return options.first { $0.id.lowercased().contains("effort") }?.value
    }

    /// "claude-sonnet-5-5" reads "Sonnet 5.5"; other slugs are left as the provider wrote them.
    public static func modelName(_ slug: String) -> String {
        let parts = slug.split(separator: "-").map(String.init)
        guard parts.first == "claude", parts.count >= 2 else { return slug }
        let family = parts[1].capitalized
        let digits = parts.dropFirst(2).prefix { $0.allSatisfy(\.isNumber) && $0.count < 8 }
        return digits.isEmpty ? family : "\(family) \(digits.joined(separator: "."))"
    }
}
