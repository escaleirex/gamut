import Foundation

/// One entry of `t3 thread list --json`: only the fields Gamut shows.
public struct T3Thread: Decodable, Equatable, Sendable {
    public let threadId: String
    public let title: String
    /// `idle`, a run status such as `running`, or a terminal one such as `completed`.
    public let status: String
    public let link: String?
    public let updatedAt: String?
    /// Marked done in T3 Code (dragged to settled, or settled by its own rules).
    public let settled: Bool?
    /// Approvals and questions the thread waits on. Only `t3 thread show` reports it.
    public var pendingRequestCount: Int?
    /// The account the thread runs on and its model, as `t3 thread list` reports them.
    public let providerInstanceId: String?
    public let model: String?
    /// The project it belongs to; the MCP list gives the id, the title comes from the projects.
    public var projectId: String?
    /// Set on a subagent's thread, which is shown inside its parent, not as a row.
    public var parentThreadId: String?
    /// A thread whose run waits on another thread is working, not waiting on the user.
    public var blockedOnThreadWait: Bool?
}

/// Turns T3 Code's thread list into agent sessions.
public enum T3Threads {
    public static let idPrefix = "t3:"

    /// The T3 thread id behind a session, or nil for any other provider.
    public static func threadID(of session: AgentSession) -> String? {
        guard session.provider == .t3, session.id.hasPrefix(idPrefix) else { return nil }
        return String(session.id.dropFirst(idPrefix.count))
    }

    /// The latest messages of `t3 thread show --json`; the thread's tool calls are not included.
    public static func messages(fromShow data: Data) -> [TranscriptMessage] {
        struct Show: Decodable {
            struct Message: Decodable {
                let role: String
                let runId: String?
                let text: String?
            }
            let messages: [Message]
        }
        guard let show = try? JSONDecoder().decode(Show.self, from: data) else { return [] }
        var seen: [String: Int] = [:]
        return show.messages.compactMap { message in
            let role: TranscriptMessage.Role
            switch message.role {
            case "user": role = .user
            case "assistant": role = .assistant
            default: return nil
            }
            guard let text = message.text, !text.isEmpty else { return nil }
            // `show` gives no message ids, and its window slides as the thread grows. The run, the
            // role and the order within them name a row without looking at the text, so a
            // message still streaming keeps its id while it grows.
            let key = "\(message.runId ?? ""):\(message.role)"
            let occurrence = seen[key, default: 0]
            seen[key] = occurrence + 1
            return TranscriptMessage(id: "\(key)#\(occurrence)", role: role, text: text)
        }
    }
    public static func decode(_ data: Data) throws -> [T3Thread] {
        struct Wrapped: Decodable { let threads: [T3Thread] }
        let decoder = JSONDecoder()
        if let list = try? decoder.decode([T3Thread].self, from: data) { return list }
        return try decoder.decode(Wrapped.self, from: data).threads
    }

    /// Run statuses that mean nothing is running; any other status is work in progress.
    private static let settled: Set<String> = [
        "idle", "completed", "failed", "cancelled", "interrupted", "rolled_back",
    ]

    /// A thread waits on the user when it has pending requests, whatever its run status says.
    public static func activity(for thread: T3Thread) -> AgentActivity {
        let status = thread.status.lowercased()
        if settled.contains(status) { return .idle }
        // The MCP list says "waiting" itself; the CLI's list only knows from the pending count.
        let asking = status == "waiting" && thread.blockedOnThreadWait != true
        return (thread.pendingRequestCount ?? 0) > 0 || asking ? .waitingForUser : .thinking
    }

    /// Whether `t3 thread list` shows enough: only a working thread can have pending requests.
    public static func mayBeWaiting(_ thread: T3Thread) -> Bool {
        activity(for: thread) != .idle
    }

    /// `pendingRequestCount` from `t3 thread show --json`, which wraps the thread in `thread`.
    public static func pendingRequests(fromShow data: Data) -> Int? {
        struct Show: Decodable { let thread: T3Thread }
        return (try? JSONDecoder().decode(Show.self, from: data))?.thread.pendingRequestCount
    }

    /// The provider instance and model a thread runs on, from `t3 thread show --json`. A new
    /// thread reuses them, since T3 Code projects have no default model to fall back on.
    public static func modelSelection(fromShow data: Data) -> (provider: String, model: String)? {
        struct Show: Decodable {
            struct Thread: Decodable {
                let providerInstanceId: String?
                let model: String?
            }
            let thread: Thread
        }
        guard let thread = (try? JSONDecoder().decode(Show.self, from: data))?.thread,
            let provider = thread.providerInstanceId, let model = thread.model
        else { return nil }
        return (provider, model)
    }

    /// Every thread T3 Code hasn't settled, plus any that still works. Settling is T3's own
    /// way of saying "done with this", so Gamut follows it instead of guessing from the age.
    public static func sessions(
        _ threads: [T3Thread], cwd: String?, project: String? = nil, icon: URL? = nil,
        environment: String? = nil, efforts: [String: String] = [:], now: Date
    ) -> [AgentSession] {
        threads.compactMap { thread in
            let activity = activity(for: thread)
            guard activity != .idle || thread.settled != true else { return nil }
            let updated = thread.updatedAt.flatMap(date) ?? now
            var session = AgentSession(
                id: "\(idPrefix)\(thread.threadId)", title: thread.title, cwd: cwd, provider: .t3,
                activity: activity, startedAt: updated, updatedAt: updated)
            session.link = thread.link.flatMap(URL.init(string:))
            session.project = project
            session.projectIcon = icon
            session.providerInstance = thread.providerInstanceId
            session.model = thread.model.map(T3Providers.modelName)
            session.environment = environment
            session.effort = efforts[thread.threadId]
            return session
        }
    }

    /// Threads T3 Code shows under "Settled", which Gamut only counts.
    public static func settledCount(_ threads: [T3Thread]) -> Int {
        threads.filter { activity(for: $0) == .idle && $0.settled == true }.count
    }

    private static func date(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }
}
