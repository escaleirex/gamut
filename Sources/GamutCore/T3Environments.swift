import Foundation

/// Another T3 Code environment linked to this computer (`t3 environment link`).
public struct T3Environment: Equatable, Sendable {
    public let id: String
    public let label: String

    public init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

/// Reads the answers of T3 Code's MCP tools `t3_environment_links`, `t3_thread_list` and
/// `t3_project_list`: the only way to see the threads of the environments linked here, since
/// `t3 thread list` only knows this computer's projects.
public enum T3Environments {
    /// The linked environments that answer now.
    public static func reachable(fromLinks data: Data) -> [T3Environment] {
        struct Links: Decodable {
            struct Link: Decodable {
                let environmentId: String
                let label: String?
                let status: String
            }
            let links: [Link]
        }
        let links = (try? JSONDecoder().decode(Links.self, from: data))?.links ?? []
        return links.filter { $0.status == "reachable" }
            .map { T3Environment(id: $0.environmentId, label: $0.label ?? $0.environmentId) }
    }

    /// Project titles by project id.
    public static func projectTitles(fromList data: Data) -> [String: String] {
        struct Projects: Decodable {
            struct Project: Decodable {
                let id: String
                let title: String
            }
            let projects: [Project]
        }
        let projects = (try? JSONDecoder().decode(Projects.self, from: data))?.projects ?? []
        return Dictionary(
            projects.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
    }

    /// The threads that are rows of their own: a subagent lives inside its parent.
    public static func threads(fromList data: Data) -> [T3Thread] {
        ((try? T3Threads.decode(data)) ?? []).filter {
            $0.parentThreadId == nil && !$0.threadId.hasPrefix("thread:subagent:")
        }
    }

    /// One environment's threads as sessions, filed under their project's title and labelled
    /// with the environment's name. The folder is another computer's, so there is no `cwd`.
    public static func sessions(
        _ threads: [T3Thread], in environment: T3Environment, projects: [String: String],
        now: Date
    ) -> [AgentSession] {
        let byProject = Dictionary(grouping: threads) { $0.projectId ?? "" }
        return byProject.flatMap { id, threads in
            T3Threads.sessions(
                threads, cwd: nil, project: projects[id], environment: environment.label, now: now)
        }
        .sorted { $0.updatedAt > $1.updatedAt }
    }

    /// The messages of `t3_thread_read`, oldest first. Tool calls aren't included.
    public static func messages(fromRead data: Data) -> [TranscriptMessage] {
        struct Read: Decodable {
            struct Item: Decodable {
                let position: Int
                let itemId: String
                let type: String
                let text: String?
            }
            let items: [Item]
        }
        let items = (try? JSONDecoder().decode(Read.self, from: data))?.items ?? []
        return items.sorted { $0.position < $1.position }.compactMap { item in
            guard let text = item.text, !text.isEmpty else { return nil }
            switch item.type {
            case "user_message": return TranscriptMessage(id: item.itemId, role: .user, text: text)
            case "assistant_message":
                return TranscriptMessage(id: item.itemId, role: .assistant, text: text)
            default: return nil
            }
        }
    }

    /// Active accounts in `orchestrator_capabilities` for a linked environment, skipping disabled
    /// or unauthenticated ones. Each id is scoped to its environment so accounts named alike on
    /// two computers don't collide.
    public static func accounts(
        fromCapabilities data: Data, environment: T3Environment
    ) -> [ProviderInstance] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let list = root["providers"] as? [[String: Any]]
        else { return [] }
        return list.compactMap { entry in
            guard let id = entry["providerInstanceId"] as? String,
                (entry["constraints"] as? [Any])?.isEmpty ?? true
            else { return nil }
            let driver = (entry["driverKind"] as? String) ?? id
            let name = (entry["displayName"] as? String)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .flatMap { $0.isEmpty ? nil : $0 }
            return ProviderInstance(
                id: "\(environment.id):\(id)", driver: driver, displayName: name,
                environment: environment.label)
        }
    }
}
