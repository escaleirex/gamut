import AppKit
import GamutCore
import UniformTypeIdentifiers

/// A file or image waiting in the reply box to be sent with the next message.
struct ComposerAttachment: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let mimeType: String
    let isImage: Bool
    let data: Data
    var thumbnail: NSImage? { isImage ? NSImage(data: data) : nil }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }

    /// A file from disk. Images up to 10 MB and files up to 50 MB, T3 Code's own limits.
    static func file(at url: URL) -> ComposerAttachment? {
        let type = UTType(filenameExtension: url.pathExtension)
        let isImage = type?.conforms(to: .image) ?? false
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe),
            !data.isEmpty, data.count <= (isImage ? 10 : 50) * 1_048_576
        else { return nil }
        return ComposerAttachment(
            name: url.lastPathComponent,
            mimeType: type?.preferredMIMEType ?? "application/octet-stream",
            isImage: isImage, data: data)
    }

    /// What ⌘V brings in: copied files, or a copied image such as a screenshot.
    static func fromPasteboard(_ board: NSPasteboard = .general) -> [ComposerAttachment] {
        let urls =
            board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
            as? [URL] ?? []
        if !urls.isEmpty { return urls.compactMap(file(at:)) }
        guard board.string(forType: .string) == nil,
            let image = NSImage(pasteboard: board), let tiff = image.tiffRepresentation,
            let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]),
            png.count <= 10 * 1_048_576
        else { return [] }
        return [
            ComposerAttachment(
                name: "Pasted image.png", mimeType: "image/png", isImage: true, data: png)
        ]
    }
}

/// How a message reaches a thread that is already working.
enum T3SendMode: String {
    case auto, queue, steer
}

/// What the island does through T3 Code's MCP server: stop, steer, queue, attach, switch models.
@MainActor
final class T3Controller {
    private let model: NotchModel
    private let api = T3API()

    init(model: NotchModel) {
        self.model = model
        Task { await refresh() }
    }

    /// What each linked environment showed last time, so one that fails to answer for a moment
    /// keeps its rows instead of blinking out of the list.
    private var linked: [String: [AgentSession]] = [:]
    private var projectTitles: [String: [String: String]] = [:]
    /// The linked environment each remote thread lives in, by thread id.
    private var remoteThreads: [String: String] = [:]
    private var lastRemoteAccountsRefresh = Date.distantPast
    private var refreshingRemoteAccounts = false

    func environmentID(ofThread threadID: String) -> String? { remoteThreads[threadID] }

    private nonisolated static func target(
        _ threadID: String, in environment: String?, _ extra: [String: Any] = [:]
    ) -> [String: Any] {
        var args: [String: Any] = extra
        args["threadId"] = threadID
        if let environment { args["environmentId"] = environment }
        return args
    }

    /// The open threads of the environments linked to this computer, read through T3 Code's MCP
    /// tools; nil while Gamut isn't connected, since `t3 thread list` only sees this computer.
    func linkedSessions() async -> [AgentSession]? {
        guard await api.isConnected,
            let answer = try? await api.call("t3_environment_links", [:])
        else {
            linked = [:]
            return nil
        }
        let environments = T3Environments.reachable(fromLinks: Data(answer.utf8))
        await refreshRemoteAccounts(for: environments)
        linked = linked.filter { id, _ in environments.contains { $0.id == id } }
        for environment in environments {
            guard
                let list = try? await api.call(
                    "t3_thread_list",
                    [
                        "allProjects": true, "environmentId": environment.id, "settled": false,
                        "limit": 100,
                    ])
            else { continue }
            let threads = T3Environments.threads(fromList: Data(list.utf8))
            var titles = projectTitles[environment.id] ?? [:]
            if threads.contains(where: { $0.projectId.map { titles[$0] == nil } ?? false }),
                let projects = try? await api.call(
                    "t3_project_list", ["environmentId": environment.id, "limit": 200])
            {
                titles = T3Environments.projectTitles(fromList: Data(projects.utf8))
                projectTitles[environment.id] = titles
            }
            linked[environment.id] = T3Environments.sessions(
                threads, in: environment, projects: titles, now: Date())
        }
        remoteThreads = [:]
        for (id, sessions) in linked {
            for session in sessions {
                if let thread = T3Threads.threadID(of: session) { remoteThreads[thread] = id }
            }
        }
        return linked.values.flatMap { $0 }
    }

    /// The latest messages of a thread that lives in another linked environment.
    func remoteMessages(threadID: String) async -> [TranscriptMessage]? {
        guard let environment = remoteThreads[threadID],
            let text = try? await api.call(
                "t3_thread_read",
                [
                    "threadId": threadID, "environmentId": environment, "limit": 40,
                    "maxCharsPerItem": 8000,
                ])
        else { return nil }
        return T3Environments.messages(fromRead: Data(text.utf8))
    }

    /// Active provider accounts on every reachable linked environment, via `orchestrator_capabilities`.
    func refreshRemoteAccounts(force: Bool = false) async {
        guard await api.isConnected else {
            if !model.remoteProviderInstances.isEmpty { model.remoteProviderInstances = [:] }
            return
        }
        guard force || Date().timeIntervalSince(lastRemoteAccountsRefresh) >= 60 else { return }
        guard let answer = try? await api.call("t3_environment_links", [:]) else { return }
        let environments = T3Environments.reachable(fromLinks: Data(answer.utf8))
        await refreshRemoteAccounts(for: environments, force: force)
    }

    private func refreshRemoteAccounts(
        for environments: [T3Environment], force: Bool = false
    ) async {
        guard !refreshingRemoteAccounts,
            force || Date().timeIntervalSince(lastRemoteAccountsRefresh) >= 60
        else { return }
        refreshingRemoteAccounts = true
        defer {
            refreshingRemoteAccounts = false
            lastRemoteAccountsRefresh = Date()
        }
        var found: [String: ProviderInstance] = [:]
        for environment in environments {
            guard
                let text = try? await api.call(
                    "orchestrator_capabilities", ["environmentId": environment.id])
            else { continue }
            for account in T3Environments.accounts(
                fromCapabilities: Data(text.utf8), environment: environment)
            {
                found[account.id] = account
            }
        }
        if model.remoteProviderInstances != found { model.remoteProviderInstances = found }
    }

    func refresh() async {
        let connected = await api.isConnected
        if model.t3Connected != connected { model.t3Connected = connected }
        if connected, model.t3Providers.isEmpty { await loadProviders() }
    }

    /// Approving Gamut happens on a T3 Code page that wants a sign-in code when the browser has
    /// no session, so Gamut makes one (read and operate threads only, five minutes), puts it on
    /// the clipboard and shows it next to the Connect button.
    func connect() {
        Task {
            let code = await Task.detached(priority: .userInitiated) {
                T3CLI.run(T3MCP.signInCodeArguments).flatMap(T3MCP.signInCode(fromPairing:))
            }.value
            if let code {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(code, forType: .string)
            }
            model.t3SignInCode = code
            defer { model.t3SignInCode = nil }
            do {
                try await api.connect()
                await refresh()
            } catch {
                model.replyError = error.localizedDescription
            }
        }
    }

    /// Approves Gamut again, for when T3 Code was given less access than a thread runs with.
    func reconnect() {
        Task {
            await api.disconnect()
            model.replyError = nil
            connect()
        }
    }

    func disconnect() {
        Task {
            await api.disconnect()
            await refresh()
        }
    }

    func stop(threadID: String) {
        let environment = remoteThreads[threadID]
        run {
            try await self.api.call(
                "t3_thread_interrupt", Self.target(threadID, in: environment))
        }
    }

    func send(_ text: String, mode: T3SendMode, attachments: [ComposerAttachment], threadID: String)
    {
        let environment = remoteThreads[threadID]
        run {
            if attachments.isEmpty {
                try await self.api.call(
                    "t3_thread_send",
                    Self.target(
                        threadID, in: environment, ["message": text, "mode": mode.rawValue]))
                return
            }
            var sent: [[String: Any]] = []
            for item in attachments {
                let prepared = try await self.api.call(
                    "t3_attachment_prepare_upload",
                    [
                        "upload": [
                            "type": item.isImage ? "image" : "file", "name": item.name,
                            "mimeType": item.mimeType, "sizeBytes": item.data.count,
                        ]
                    ])
                guard let slot = T3Models.upload(fromPrepare: prepared) else {
                    throw T3API.Failure.message("T3 Code gave no place to upload \(item.name).")
                }
                var request = URLRequest(url: slot.url)
                request.httpMethod = "POST"
                request.setValue(item.mimeType, forHTTPHeaderField: "content-type")
                let (_, response) = try await URLSession.shared.upload(
                    for: request, from: item.data)
                guard (response as? HTTPURLResponse)?.statusCode == 204 else {
                    throw T3API.Failure.message("Uploading \(item.name) failed.")
                }
                sent.append([
                    "type": item.isImage ? "image" : "file", "id": slot.id, "name": item.name,
                    "mimeType": item.mimeType, "sizeBytes": item.data.count,
                ])
            }
            try await self.api.call(
                "t3_thread_send_attachments",
                Self.target(threadID, in: environment, ["message": text, "attachments": sent]))
        }
    }

    func loadProviders() async {
        guard let text = try? await api.call("orchestrator_capabilities", [:]) else { return }
        model.t3Providers = T3Models.providers(fromCapabilities: text)
    }

    func loadSelection(threadID: String) {
        Task {
            guard let text = try? await api.call("t3_thread_configure", ["threadId": threadID]),
                let selection = T3Models.selection(fromConfigure: text)
            else { return }
            model.t3Selection = .init(
                provider: selection.provider, model: selection.model, effort: selection.effort,
                ultracode: selection.ultracode, access: selection.access)
        }
    }

    func choose(
        provider: String, model modelID: String, effort: String?, ultracode: Bool,
        threadID: String
    ) {
        model.t3Selection = .init(
            provider: provider, model: modelID, effort: effort, ultracode: ultracode,
            access: model.t3Selection?.access)
        let configure: () async throws -> Void = {
            var selection: [String: Any] = ["instanceId": provider, "model": modelID]
            var options: [String: Any] = [:]
            if let effort { options["effort"] = effort }
            if ultracode { options["ultracode"] = true }
            if !options.isEmpty { selection["options"] = options }
            _ = try await self.api.call(
                "t3_thread_configure", ["threadId": threadID, "modelSelection": selection])
        }
        run(configure, onFailure: { self.loadSelection(threadID: threadID) })
    }

    /// `onFailure` undoes what the island showed before T3 Code answered.
    private func run(
        _ work: @escaping () async throws -> Void, onFailure: @escaping () -> Void = {}
    ) {
        model.replyError = nil
        Task {
            do {
                try await work()
            } catch T3API.Failure.notConnected {
                await refresh()
                model.replyError = "Connect Gamut to T3 Code first."
            } catch {
                model.replyError = error.localizedDescription
                onFailure()
            }
        }
    }
}
