import Foundation

/// A subagent a T3 Code thread started. Read-only: T3 Code doesn't let anyone write to one.
public struct T3Subagent: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let model: String?
    public let effort: String?
    public let status: String
    public let result: String?

    public var isRunning: Bool { ["running", "pending", "waiting"].contains(status) }
}

/// Turns the items T3 Code keeps for a thread (its orchestration events) into a conversation
/// with tool calls, which `t3 thread show` leaves out.
public enum T3Timeline {
    static let detailLimit = 1_500

    /// One `turn-item` payload as a message, or nil for items that aren't worth a line
    /// (reasoning, checkpoints, empty text).
    public static func message(fromItem json: String) -> TranscriptMessage? {
        guard let item = object(json), let id = item["id"] as? String,
            let type = item["type"] as? String
        else { return nil }
        switch type {
        case "user_message", "assistant_message":
            guard
                let text = (item["text"] as? String)?.trimmingCharacters(
                    in: .whitespacesAndNewlines),
                !text.isEmpty
            else { return nil }
            return TranscriptMessage(
                id: id, role: type == "user_message" ? .user : .assistant, text: text)
        case "command_execution":
            let input = (item["input"] as? String) ?? ""
            return TranscriptMessage(
                id: id, role: .tool, text: firstLine(input), tool: "Bash",
                detail: clipped(item["output"] as? String))
        case "dynamic_tool":
            let name = (item["toolName"] as? String) ?? "Tool"
            let title = (item["title"] as? String) ?? ""
            return TranscriptMessage(
                id: id, role: .tool, text: title.isEmpty ? name : title, tool: name,
                detail: clipped(text(of: item["output"])))
        case "web_search":
            let patterns = (item["patterns"] as? [String]) ?? []
            let results = (item["results"] as? [[String: Any]]) ?? []
            let urls = results.compactMap { $0["url"] as? String }.joined(separator: "\n")
            return TranscriptMessage(
                id: id, role: .tool, text: patterns.joined(separator: ", "), tool: "Search",
                detail: clipped(urls))
        default:
            return nil
        }
    }

    /// A `subagent` node payload.
    public static func subagent(fromNode json: String) -> T3Subagent? {
        guard let node = object(json), let id = node["id"] as? String else { return nil }
        let selection = node["modelSelection"] as? [String: Any]
        let effort = (selection?["options"]).flatMap {
            try? JSONSerialization.data(withJSONObject: $0)
        }.flatMap { String(data: $0, encoding: .utf8) }.flatMap(T3Providers.effort(fromOptions:))
        return T3Subagent(
            id: id, title: (node["title"] as? String) ?? "Subagent",
            model: (node["model"] as? String).map(T3Providers.modelName), effort: effort,
            status: (node["status"] as? String) ?? "", result: node["result"] as? String)
    }

    private static func object(_ json: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
    }

    private static func firstLine(_ text: String) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? text
    }

    /// Tool output is a string, or a `content` array of text blocks (images are skipped).
    private static func text(of output: Any?) -> String? {
        if let text = output as? String { return text }
        guard let content = (output as? [String: Any])?["content"] as? [[String: Any]] else {
            return nil
        }
        return content.compactMap { $0["text"] as? String }.joined(separator: "\n")
    }

    private static func clipped(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty
        else { return nil }
        return text.count > detailLimit ? String(text.prefix(detailLimit)) + "…" : text
    }
}
