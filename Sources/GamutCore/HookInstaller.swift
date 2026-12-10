import Foundation

/// Adds and removes Gamut's entries in an agent's JSON hook configuration.
public enum HookInstaller {
    public enum InstallError: Error, Equatable {
        case settingsNotAnObject
        case invalidHooks
        case unsupportedVersion
    }

    /// Trailing shell comment that identifies Gamut's hook commands.
    static let marker = "# gamut"
    /// The marker from before the rename: hooks installed then are still ours to update or remove.
    private static let legacyMarker = "# spectrum"

    static let events: [AgentEvent.Kind] = [
        .sessionStart, .userPromptSubmit, .preToolUse, .postToolUse, .notification,
        .permissionRequest, .stop, .subagentStop, .sessionEnd,
    ]

    private static let codexEvents: [AgentEvent.Kind] = [
        .sessionStart, .userPromptSubmit, .preToolUse, .postToolUse, .permissionRequest,
        .stop, .interrupt, .sessionEnd,
    ]

    /// Tool starts aren't hooked: a PreToolUse hook must answer with an allow/deny decision.
    private static let antigravityEvents = ["SessionStart", "PostToolUse", "Stop"]
    /// Our entry's key in Antigravity's hooks.json.
    private static let antigravityKey = "gamut"

    private static func events(for provider: AgentProvider) -> [AgentEvent.Kind] {
        provider == .codex ? codexEvents : events
    }

    private static func eventNames(for provider: AgentProvider) -> [String] {
        switch provider {
        case .cursor: AgentEvent.cursorEvents.keys.sorted()
        case .copilot:
            ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "Stop", "SessionEnd"]
        case .antigravity: antigravityEvents
        case .claude, .codex, .t3: events(for: provider).map(\.rawValue)
        }
    }

    /// How long a permission hook waits for the island before the agent shows its own dialog.
    public static let permissionWait = 60

    public static func command(executablePath: String, provider: AgentProvider = .claude) -> String
    {
        let quoted = "'" + executablePath.replacingOccurrences(of: "'", with: #"'\''"#) + "'"
        let arguments = provider == .claude ? "hook" : "hook \(provider.rawValue)"
        // Copilot treats a failed pre-tool command as a denial. A missing app must stay neutral.
        let fallback = provider == .copilot ? " || true" : ""
        return "\(quoted) \(arguments)\(fallback) \(marker)"
    }

    public static func installing(
        into settings: [String: Any], command: String, provider: AgentProvider = .claude
    ) -> [String: Any] {
        if provider.usesNamedHooks {
            let handler: [String: Any] = ["type": "command", "command": command, "timeout": 5]
            var entry: [String: Any] = ["enabled": true]
            for event in antigravityEvents {
                entry[event] =
                    event == "PostToolUse" ? [["matcher": "*", "hooks": [handler]]] : [handler]
            }
            var result = settings
            result[antigravityKey] = entry
            return result
        }
        var result = removing(from: settings, provider: provider)
        var hooks = result["hooks"] as? [String: Any] ?? [:]
        if provider.usesFlatHooks {
            for event in eventNames(for: provider) {
                var entries = hooks[event] as? [[String: Any]] ?? []
                let timeout = provider == .copilot ? "timeoutSec" : "timeout"
                entries.append(["type": "command", "command": command, timeout: 5])
                hooks[event] = entries
            }
            result["version"] = 1
            result["hooks"] = hooks
            return result
        }
        for event in events(for: provider) {
            let timeout: Int
            switch event {
            case .permissionRequest: timeout = permissionWait + 15
            case .interrupt where provider == .codex, .sessionEnd where provider == .codex:
                timeout = 3
            default: timeout = 5
            }
            var group: [String: Any] = [
                "hooks": [["type": "command", "command": command, "timeout": timeout]]
            ]
            if provider == .claude, [.preToolUse, .postToolUse, .permissionRequest].contains(event)
            {
                group["matcher"] = "*"
            }
            var groups = hooks[event.rawValue] as? [Any] ?? []
            groups.append(group)
            hooks[event.rawValue] = groups
        }
        result["hooks"] = hooks
        return result
    }

    public static func removing(
        from settings: [String: Any], provider: AgentProvider = .claude
    ) -> [String: Any] {
        if provider.usesNamedHooks {
            var result = settings
            result[antigravityKey] = nil
            return result
        }
        guard var hooks = settings["hooks"] as? [String: Any] else { return settings }
        for (event, value) in hooks {
            guard let groups = value as? [Any] else { continue }
            if provider.usesFlatHooks {
                let kept = groups.filter { !isGamutEntry($0) }
                hooks[event] = kept.isEmpty ? nil : kept
                continue
            }
            let kept = groups.compactMap { group -> Any? in
                guard var dict = group as? [String: Any], let entries = dict["hooks"] as? [Any]
                else { return group }
                let remaining = entries.filter { !isGamutEntry($0) }
                if remaining.count == entries.count { return group }
                if remaining.isEmpty { return nil }
                dict["hooks"] = remaining
                return dict
            }
            hooks[event] = kept.isEmpty ? nil : kept
        }
        var result = settings
        result["hooks"] = hooks.isEmpty && !provider.usesFlatHooks ? nil : hooks
        return result
    }

    /// Installs hooks into the settings file, keeping a one-time backup of the original.
    public static func install(
        executablePath: String, settingsURL: URL, provider: AgentProvider = .claude
    ) throws {
        let settings = try readSettings(at: settingsURL)
        if provider.usesFlatHooks, let version = settings["version"], version as? Int != 1 {
            throw InstallError.unsupportedVersion
        }
        if !provider.usesNamedHooks, let hooks = settings["hooks"] {
            guard hooks is [String: [[String: Any]]]
            else { throw InstallError.invalidHooks }
        }
        let backup = settingsURL.appendingPathExtension("gamut-backup")
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: settingsURL.path),
            !fileManager.fileExists(atPath: backup.path)
        {
            try fileManager.copyItem(at: settingsURL, to: backup)
        }
        let updated = installing(
            into: settings, command: command(executablePath: executablePath, provider: provider),
            provider: provider)
        try writeSettings(updated, to: settingsURL)
    }

    public static func uninstall(settingsURL: URL, provider: AgentProvider = .claude) throws {
        let settings = try readSettings(at: settingsURL)
        guard hasGamutHooks(in: settings, provider: provider) else { return }
        try writeSettings(removing(from: settings, provider: provider), to: settingsURL)
    }

    /// True when Gamut's hooks exist but don't match what this copy would install: they call
    /// a different executable (a development build vs. the installed app) or miss an event a
    /// newer version listens to.
    public static func needsUpdate(
        settingsURL: URL, executablePath: String, provider: AgentProvider = .claude
    ) -> Bool {
        guard let settings = try? readSettings(at: settingsURL) else { return false }
        if provider.usesNamedHooks {
            guard let entry = settings[antigravityKey] as? [String: Any] else { return false }
            let found = antigravityEvents.map { event -> String? in
                let groups = entry[event] as? [[String: Any]] ?? []
                let handlers =
                    event == "PostToolUse"
                    ? groups.flatMap { $0["hooks"] as? [[String: Any]] ?? [] } : groups
                return handlers.count == 1 ? handlers[0]["command"] as? String : nil
            }
            let expected = command(executablePath: executablePath, provider: provider)
            return found.contains { $0 != expected }
        }
        guard let hooks = settings["hooks"] as? [String: [[String: Any]]] else { return false }
        let expected = command(executablePath: executablePath, provider: provider)
        func commands(_ groups: [[String: Any]]) -> [String] {
            let entries =
                provider.usesFlatHooks
                ? groups : groups.flatMap { $0["hooks"] as? [[String: Any]] ?? [] }
            return
                entries
                .compactMap { $0["command"] as? String }
                .filter { $0.hasSuffix(marker) }
        }
        let installed = hooks.mapValues(commands)
        let allCommands = installed.values.joined()
        guard !allCommands.isEmpty else { return false }
        return allCommands.contains { $0 != expected }
            || eventNames(for: provider).contains { installed[$0]?.count != 1 }
    }

    public static func isInstalled(settingsURL: URL, provider: AgentProvider = .claude) -> Bool {
        guard let settings = try? readSettings(at: settingsURL) else { return false }
        return hasGamutHooks(in: settings, provider: provider)
    }

    private static func hasGamutHooks(in settings: [String: Any], provider: AgentProvider)
        -> Bool
    {
        if provider.usesNamedHooks { return settings[antigravityKey] is [String: Any] }
        guard let hooks = settings["hooks"] as? [String: [[String: Any]]] else { return false }
        if provider.usesFlatHooks { return hooks.values.joined().contains(where: isGamutEntry) }
        return hooks.values.joined().contains { group in
            (group["hooks"] as? [Any])?.contains(where: isGamutEntry) == true
        }
    }

    private static func isGamutEntry(_ entry: Any) -> Bool {
        guard let command = (entry as? [String: Any])?["command"] as? String else { return false }
        return command.hasSuffix(marker) || command.hasSuffix(legacyMarker)
    }

    private static func readSettings(at url: URL) throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        let data = try Data(contentsOf: url)
        if data.isEmpty { return [:] }
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw InstallError.settingsNotAnObject
        }
        return object
    }

    private static func writeSettings(_ settings: [String: Any], to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONSerialization.data(
            withJSONObject: settings,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: url, options: .atomic)
    }
}
