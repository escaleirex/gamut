import Foundation

/// Sessions split the way the office is laid out: desks, meeting room and lounge.
public struct SessionGroups: Equatable, Sendable {
    /// Claude Code sessions that are working or waiting for the user.
    public var code: [AgentSession] = []
    /// Claude app conversations in progress: Claude thinking or answering, or the user's turn.
    public var chats: [AgentSession] = []
    /// Sessions with nothing going on, Claude Code or chat.
    public var afk: [AgentSession] = []

    /// A project's sessions, the way T3 Code's sidebar files them.
    public struct ProjectGroup: Equatable, Sendable, Identifiable {
        public let name: String
        /// The computer the project lives on, when sessions come from more than one.
        public let environment: String?
        public var sessions: [AgentSession]
        public var icon: URL? { sessions.lazy.compactMap(\.projectIcon).first }
        /// Two computers may have a project of the same name: they stay separate groups.
        public var id: String { "\(environment ?? "")/\(name)" }
    }

    /// T3 Code sessions by project, the most recently active project first. The office still
    /// seats them at desks through `code` and `afk`; the list shows them here instead.
    public private(set) var t3Projects: [ProjectGroup] = []

    public init(_ sessions: [AgentSession]) {
        for session in sessions {
            switch (session.kind, session.activity) {
            case (_, .idle), (_, .finished): afk.append(session)
            case (.chat, _): chats.append(session)
            case (.code, _): code.append(session)
            }
        }
        let t3 = sessions.filter { $0.provider == .t3 }.sorted { $0.updatedAt > $1.updatedAt }
        struct Key: Hashable {
            let environment: String?
            let project: String
        }
        t3Projects = Dictionary(grouping: t3) {
            Key(environment: $0.environment, project: $0.project ?? "No project")
        }
        .map {
            ProjectGroup(name: $0.key.project, environment: $0.key.environment, sessions: $0.value)
        }
        .sorted {
            ($0.sessions.first?.updatedAt ?? .distantPast)
                > ($1.sessions.first?.updatedAt ?? .distantPast)
        }
    }

    /// Providers that get a section of their own; T3 Code has its project groups instead.
    public static let sectionProviders = AgentProvider.allCases.filter { $0 != .t3 }

    /// Sessions with nothing going on, as the list shows them.
    public var listAFK: [AgentSession] { afk.filter { $0.provider != .t3 } }

    public var isEmpty: Bool { code.isEmpty && chats.isEmpty && afk.isEmpty }

    public func code(for provider: AgentProvider) -> [AgentSession] {
        code.filter { $0.provider == provider }
    }

    /// How many rows each section of the list draws, top to bottom; a collapsed project keeps
    /// its header and hides its rows.
    public func sectionRows(collapsed: Set<String> = []) -> [Int] {
        (Self.sectionProviders.map { code(for: $0).count }
            + t3Projects.map { collapsed.contains($0.id) ? 0 : $0.sessions.count }
            + [chats.count, listAFK.count])
            .enumerated().compactMap { index, count in
                // A project is a section even when it is folded; the others only with rows.
                let project =
                    index >= Self.sectionProviders.count
                    && index < Self.sectionProviders.count + t3Projects.count
                return count > 0 || project ? count : nil
            }
    }

    /// Top to bottom as the list draws them; `collapsed` projects hide their rows.
    public func listOrder(collapsed: Set<String> = []) -> [AgentSession] {
        Self.sectionProviders.flatMap(code(for:))
            + t3Projects.filter { !collapsed.contains($0.id) }.flatMap(\.sessions)
            + chats + listAFK
    }
}

/// Which sessions the list shows: everything, or only those in one state.
public enum SessionFilter: String, CaseIterable, Sendable {
    case all = "All"
    case working = "Working"
    case waiting = "Waiting"
    case done = "Done"

    public func matches(_ session: AgentSession) -> Bool {
        switch self {
        case .all: true
        case .working: session.activity.isWorking
        case .waiting: session.activity == .waitingForUser
        case .done: session.activity == .idle || session.activity == .finished
        }
    }
}
