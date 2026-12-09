import Foundation

public enum AgentProvider: String, CaseIterable, Decodable, Sendable {
    case claude
    case codex
    case cursor
    case copilot
    /// T3 Code threads, read from its `t3` CLI rather than through hooks.
    case t3

    public var name: String {
        switch self {
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .cursor: "Cursor"
        case .copilot: "GitHub Copilot"
        case .t3: "T3 Code"
        }
    }

    public var hooksURL: URL {
        switch self {
        case .claude: SpectrumPaths.claudeSettings
        case .codex: SpectrumPaths.codexHooks
        case .cursor: SpectrumPaths.cursorHooks
        case .copilot: SpectrumPaths.copilotHooks
        // Never read: T3 Code has no hooks (`hooked` leaves it out).
        case .t3: SpectrumPaths.copilotHooks
        }
    }

    public var supportsTranscript: Bool { self == .claude || self == .codex }
    public var supportsPermissionHooks: Bool { self == .claude || self == .codex }

    /// Providers that report through hook events and so have hooks to install.
    public static let hooked = allCases.filter { $0 != .t3 }

    var usesFlatHooks: Bool { self == .cursor || self == .copilot }
}
