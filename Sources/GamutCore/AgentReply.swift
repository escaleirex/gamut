import Foundation

/// Sending a prompt to a Claude Code session without its terminal: `claude -p --resume <id>`
/// continues the same session in the background, so the reply lands in its transcript.
public enum AgentReply {
    /// Places `claude` usually lives; a GUI app doesn't inherit the shell's PATH.
    public static let searchPaths = [
        "~/.local/bin", "~/.claude/local", "/opt/homebrew/bin", "/usr/local/bin",
    ]

    /// Replying while a Claude Code agent works would run two turns on one session at once.
    /// T3 Code queues a message sent to a busy thread as its next turn.
    public static func canReply(to session: AgentSession) -> Bool {
        guard session.kind == .code else { return false }
        switch session.provider {
        case .claude: return !session.activity.isWorking
        case .t3: return true
        case .codex, .cursor, .copilot, .antigravity: return false
        }
    }

    public static func arguments(sessionID: String, prompt: String) -> [String] {
        ["-p", "--resume", sessionID, prompt]
    }

    /// A login shell command that finds `claude` on the user's PATH plus the usual install
    /// locations, with session id and prompt passed as positional arguments, never interpolated.
    public static func shellScript(home: String) -> String {
        let extra = searchPaths.map { $0.replacingOccurrences(of: "~", with: home) }
        return #"PATH="\#(extra.joined(separator: ":")):$PATH" exec claude "$@""#
    }

    /// Trims and rejects empty prompts.
    public static func normalizedPrompt(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// A reply that quotes part of the agent's last answer, with the user's note on it.
    public static func withQuote(_ quote: String?, note: String, reply: String) -> String? {
        let parts: [String] = [
            quote.flatMap(normalizedPrompt).map {
                $0.split(separator: "\n", omittingEmptySubsequences: false)
                    .map { "> \($0)" }.joined(separator: "\n")
            },
            normalizedPrompt(note),
            normalizedPrompt(reply),
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: "\n\n")
    }
}
