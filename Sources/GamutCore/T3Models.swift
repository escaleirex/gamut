import Foundation

/// A model a T3 Code provider can run, with the efforts it supports.
public struct T3ModelChoice: Identifiable, Equatable, Sendable {
    public let id: String
    public let label: String
    public let efforts: [String]
    public let defaultEffort: String?
    /// Whether the model has the on/off "Ultracode" option.
    public let hasUltracode: Bool

    public init(
        id: String, label: String, efforts: [String], defaultEffort: String?,
        hasUltracode: Bool = false
    ) {
        self.id = id
        self.label = label
        self.efforts = efforts
        self.defaultEffort = defaultEffort
        self.hasUltracode = hasUltracode
    }
}

/// A provider (account) with the models it offers.
public struct T3ProviderChoice: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let driver: String
    public let models: [T3ModelChoice]

    public init(id: String, name: String, driver: String, models: [T3ModelChoice]) {
        self.id = id
        self.name = name
        self.driver = driver
        self.models = models
    }
}

/// What T3 Code's MCP tools answer about models, attachments and threads.
public enum T3Models {
    /// Providers that are enabled and list models, from `orchestrator_capabilities`.
    public static func providers(fromCapabilities text: String) -> [T3ProviderChoice] {
        guard let root = object(text), let list = root["providers"] as? [[String: Any]] else {
            return []
        }
        return list.compactMap { provider in
            guard let id = provider["providerInstanceId"] as? String,
                (provider["constraints"] as? [Any])?.isEmpty ?? true,
                let models = provider["models"] as? [[String: Any]], !models.isEmpty
            else { return nil }
            let choices = models.compactMap { model -> T3ModelChoice? in
                guard let modelID = model["id"] as? String else { return nil }
                let options = model["options"] as? [[String: Any]]
                let effort = options?.first { ($0["id"] as? String) == "effort" }
                return T3ModelChoice(
                    id: modelID,
                    label: (model["label"] as? String) ?? T3Providers.modelName(modelID),
                    efforts: (effort?["values"] as? [String]) ?? [],
                    defaultEffort: effort?["default"] as? String,
                    hasUltracode: options?.contains { ($0["id"] as? String) == "ultracode" }
                        ?? false)
            }
            let driver = (provider["driverKind"] as? String) ?? id
            return T3ProviderChoice(
                id: id, name: (provider["displayName"] as? String) ?? id, driver: driver,
                models: choices)
        }
    }

    /// The provider, model and effort a thread runs, from `t3_thread_configure`.
    public static func selection(fromConfigure text: String) -> (
        provider: String, model: String, effort: String?, ultracode: Bool, access: String?
    )? {
        guard let root = object(text), let selection = root["modelSelection"] as? [String: Any],
            let provider = selection["instanceId"] as? String,
            let model = selection["model"] as? String
        else { return nil }
        var effort: String?
        var ultracode = false
        if let options = selection["options"] as? [String: Any] {
            effort = options["effort"] as? String
            ultracode = (options["ultracode"] as? Bool) ?? false
        } else if let options = selection["options"],
            let data = try? JSONSerialization.data(withJSONObject: options),
            let json = String(data: data, encoding: .utf8)
        {
            effort = T3Providers.effort(fromOptions: json)
        }
        return (provider, model, effort, ultracode, root["runtimeMode"] as? String)
    }

    /// Where to upload an attachment's bytes, and the id to send it by, from
    /// `t3_attachment_prepare_upload`.
    public static func upload(fromPrepare text: String) -> (id: String, url: URL)? {
        guard let root = object(text), let id = root["attachmentId"] as? String,
            let link = root["uploadUrl"] as? String, let url = URL(string: link)
        else { return nil }
        return (id, url)
    }

    private static func object(_ text: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any]
    }
}
