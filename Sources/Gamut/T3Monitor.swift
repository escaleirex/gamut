import AppKit
import GamutCore
import SQLite3

/// Reads T3 Code's thread list through its own `t3` CLI, only while T3's server runs.
///
/// The CLI is T3's documented way to script a host without OAuth; its database layout is
/// internal and changes between versions, so only the project folders are read from it.
enum T3CLI {
    static let executable = FileManager.default.homeDirectoryForCurrentUser.appending(
        path: ".t3/bin/t3")
    static let database = FileManager.default.homeDirectoryForCurrentUser.appending(
        path: ".t3/userdata/statev2.sqlite")

    static let runtimeFile = FileManager.default.homeDirectoryForCurrentUser.appending(
        path: ".t3/userdata/server-runtime.json")

    /// T3's server writes its pid here. It serves the desktop app and a headless `t3 serve` alike.
    static func serverRunning() -> Bool {
        struct Runtime: Decodable { let pid: Int32 }
        guard let data = try? Data(contentsOf: runtimeFile),
            let runtime = try? JSONDecoder().decode(Runtime.self, from: data)
        else { return false }
        return kill(runtime.pid, 0) == 0
    }

    /// This computer's name in T3 Code, which labels every thread it runs.
    static func environmentName() -> String? {
        guard let data = run(["environment", "name"]) else { return nil }
        // "Studio MacBook (the machine name)": the note in brackets isn't part of the name.
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(
            in: .whitespacesAndNewlines)
        let name =
            text.range(of: " (", options: .backwards).map { String(text[..<$0.lowerBound]) } ?? text
        return name.isEmpty ? nil : name
    }

    static let settingsFile = FileManager.default.homeDirectoryForCurrentUser.appending(
        path: ".t3/userdata/settings.json")

    static func providerInstances() -> [String: ProviderInstance] {
        (try? Data(contentsOf: settingsFile)).map(T3Providers.instances(fromSettings:)) ?? [:]
    }

    /// Open threads by project, and how many T3 Code has settled.
    static func snapshot() -> (sessions: [AgentSession], settled: Int) {
        let environment = environmentName()
        let efforts = efforts()
        var sessions: [AgentSession] = []
        var settled = 0
        for project in projects() {
            guard let data = run(["thread", "list", "--json", "--project", project.root]),
                let listed = try? T3Threads.decode(data)
            else { continue }
            // The list can't tell a thread waiting on an approval from one at work.
            let threads = listed.map { thread -> T3Thread in
                guard T3Threads.mayBeWaiting(thread),
                    let shown = run(["thread", "show", thread.threadId, "--json"])
                else { return thread }
                var thread = thread
                thread.pendingRequestCount = T3Threads.pendingRequests(fromShow: shown)
                return thread
            }
            settled += T3Threads.settledCount(threads)
            sessions += T3Threads.sessions(
                threads, cwd: project.root, project: project.title,
                icon: ProjectIcon.find(inProject: project.root), environment: environment,
                efforts: efforts, now: Date())
        }
        return (sessions, settled)
    }

    /// The thread's latest items with their tool calls, and its subagents, read-only from T3's
    /// own database; falls back to the CLI's messages when the database can't be read.
    static func conversation(threadID: String) -> (
        messages: [TranscriptMessage], subagents: [T3Subagent]
    ) {
        // A thread id goes into the query text, so only plain ids are accepted.
        guard threadID.allSatisfy({ $0.isLetter || $0.isNumber || "-_:".contains($0) }) else {
            return ([], [])
        }
        func latest(_ eventType: String, limit: Int) -> [String] {
            query(
                """
                SELECT payload_json, max(sequence) FROM orchestration_events
                WHERE stream_id = '\(threadID)' AND event_type = '\(eventType)'
                GROUP BY json_extract(payload_json, '$.id')
                ORDER BY json_extract(payload_json, '$.ordinal') DESC, max(sequence) DESC
                LIMIT \(limit)
                """
            ).compactMap(\.first)
        }
        var messages = latest("turn-item.updated", limit: 80).reversed()
            .compactMap(T3Timeline.message(fromItem:))
        if messages.isEmpty {
            messages =
                run(["thread", "show", threadID, "--json", "--messages", "40"])
                .map(T3Threads.messages(fromShow:)) ?? []
        }
        let subagents = latest("subagent.updated", limit: 20).reversed()
            .compactMap(T3Timeline.subagent(fromNode:))
        return (messages, subagents)
    }

    /// Sends `text` as the thread's next message; returns why it failed, or nil on success.
    static func send(_ text: String, threadID: String) -> String? {
        pipe(text, to: ["thread", "send", threadID, "-"])
    }

    /// Starts a thread in the project at `directory`; returns why it failed, or nil on success.
    static func start(_ text: String, in directory: String) -> String? {
        guard
            let list = run(["thread", "list", "--json", "--project", directory]),
            let latest = (try? T3Threads.decode(list))?.first,
            let shown = run(["thread", "show", latest.threadId, "--json", "--messages", "1"]),
            let selection = T3Threads.modelSelection(fromShow: shown)
        else {
            return
                "Start one thread in this project from T3 Code first, so Gamut can reuse its model."
        }
        return pipe(
            text,
            to: [
                "thread", "start", directory, "-", "--provider", selection.provider,
                "--model", selection.model,
            ])
    }

    /// The text goes through stdin, so no message can be read as a flag.
    private static func pipe(_ text: String, to arguments: [String]) -> String? {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let input = Pipe()
        let errors = Pipe()
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errors
        do { try process.run() } catch { return "Couldn't start t3: \(error.localizedDescription)" }
        input.fileHandleForWriting.write(Data(text.utf8))
        try? input.fileHandleForWriting.close()
        let message = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus != 0 else { return nil }
        let reason = String(decoding: message, as: UTF8.self).split(separator: "\n").last
        return reason.map(String.init) ?? "t3 exited with \(process.terminationStatus)"
    }

    static func run(_ arguments: [String]) -> Data? {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return process.terminationStatus == 0 ? data : nil
    }

    static func projectRoots() -> [String] {
        projects().map(\.root)
    }

    /// Projects T3 Code lists, read-only: `t3` has no command for them.
    static func projects() -> [(title: String, root: String)] {
        query(
            "SELECT title, workspace_root FROM projection_projects WHERE deleted_at IS NULL AND archived_at IS NULL"
        ).compactMap { $0.count == 2 ? ($0[0], $0[1]) : nil }
    }

    /// The effort each thread last ran with, read-only: `t3 thread list` doesn't report it.
    static func efforts() -> [String: String] {
        let rows = query(
            """
            SELECT stream_id, json_extract(payload_json, '$.modelSelection.options')
            FROM orchestration_events WHERE sequence IN
            (SELECT max(sequence) FROM orchestration_events
             WHERE event_type = 'run.created' GROUP BY stream_id)
            """)
        return Dictionary(
            rows.compactMap { row in
                T3Providers.effort(fromOptions: row[1]).map { (row[0], $0) }
            }, uniquingKeysWith: { first, _ in first })
    }

    /// Runs a read-only query against T3 Code's database; every column comes back as text.
    private static func query(_ sql: String) -> [[String]] {
        var db: OpaquePointer?
        guard sqlite3_open_v2(database.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            sqlite3_close(db)
            log.error("T3 Code database not readable at \(database.path)")
            return []
        }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            // T3 changed its schema: threads or their details vanish until Gamut is updated.
            log.error("T3 Code query failed: \(String(cString: sqlite3_errmsg(db)))")
            return []
        }
        defer { sqlite3_finalize(statement) }
        var rows: [[String]] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            rows.append(
                (0..<sqlite3_column_count(statement)).map { column in
                    sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
                })
        }
        return rows
    }
}

@MainActor
final class T3Monitor {
    /// The desktop app's id, with a suffix for builds such as `-dev`.
    static let bundleIDPrefix = "com.t3tools.t3code"

    private let model: NotchModel
    private var timer: Timer?
    private var polling = false
    private var nextPoll = Date.distantPast
    private var loadingConversation = false

    init(model: NotchModel) {
        self.model = model
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer?.tolerance = 1
        tick()
    }

    /// Hands the thread to the T3 Code app, not to whatever browser handles https.
    func open(_ link: URL) {
        let workspace = NSWorkspace.shared
        let app =
            workspace.runningApplications.first {
                $0.bundleIdentifier?.hasPrefix(Self.bundleIDPrefix) == true
            }?.bundleURL ?? workspace.urlForApplication(withBundleIdentifier: Self.bundleIDPrefix)
        if let app {
            workspace.open(
                [link], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
        } else {
            workspace.open(link)
        }
    }

    /// Runs when the panel opens or its selection changes, so a conversation shows without a wait.
    func update() {
        Task { await model.t3Control?.refresh() }
        tick()
    }

    func startThread(in directory: String, prompt: String) {
        model.newSessionError = nil
        Task {
            let failure = await Task.detached(priority: .userInitiated) {
                T3CLI.start(prompt, in: directory)
            }.value
            if let failure {
                model.newSessionError = failure
                return
            }
            model.newSessionPrompt = ""
            model.newSessionOpen = false
            tick()
        }
    }

    func send(_ text: String, to session: AgentSession) {
        guard let id = T3Threads.threadID(of: session) else { return }
        if model.t3Control?.environmentID(ofThread: id) != nil {
            // Another computer's thread: the local CLI doesn't know it.
            model.t3Control?.send(text, mode: .auto, attachments: [], threadID: id)
            model.replyDraft = ""
            return
        }
        model.replyError = nil
        model.replyDraft = ""
        Task {
            let failure = await Task.detached(priority: .userInitiated) {
                T3CLI.send(text, threadID: id)
            }.value
            if let failure, model.selectedSessionID == session.id { model.replyError = failure }
            loadConversation()
        }
    }

    /// Follows the open T3 conversation, only while the panel shows it.
    private func loadConversation() {
        guard !loadingConversation, !model.settings.privacyMode, model.agentsOpen,
            model.tab == .sessions, let session = model.selectedSession,
            let id = T3Threads.threadID(of: session)
        else { return }
        loadingConversation = true
        if model.t3Control?.environmentID(ofThread: id) != nil {
            Task {
                let messages = await model.t3Control?.remoteMessages(threadID: id)
                loadingConversation = false
                guard model.selectedSessionID == session.id, let messages else { return }
                if model.transcript != messages { model.transcript = messages }
                if !model.t3Subagents.isEmpty { model.t3Subagents = [] }
            }
            return
        }
        Task {
            let (messages, subagents) = await Task.detached(priority: .userInitiated) {
                T3CLI.conversation(threadID: id)
            }.value
            loadingConversation = false
            // The selection may have moved on while the query ran.
            guard model.selectedSessionID == session.id else { return }
            if model.transcript != messages { model.transcript = messages }
            if model.t3Subagents != subagents { model.t3Subagents = subagents }
        }
    }

    private func tick() {
        guard model.settings.showT3, T3CLI.serverRunning() else {
            nextPoll = .distantPast
            if !model.t3Sessions.isEmpty { model.t3Sessions = [] }
            return
        }
        loadConversation()
        guard !polling, Date() >= nextPoll else { return }
        polling = true
        Task {
            let (sessions, settled) = await Task.detached(priority: .utility) {
                T3CLI.snapshot()
            }.value
            model.t3SettledCount = settled
            let instances = await Task.detached(priority: .utility) { T3CLI.providerInstances() }
                .value
            if model.providerInstances != instances { model.providerInstances = instances }
            // The environments linked to this computer, when Gamut is connected to T3 Code.
            let remote = await model.t3Control?.linkedSessions() ?? []
            // With several computers in the list, the local rows say which one they are.
            let name = Host.current().localizedName
            let all =
                (remote.isEmpty
                    ? sessions
                    : sessions.map {
                        var session = $0
                        session.environment = name
                        return session
                    }) + remote
            polling = false
            // Each poll spawns the CLI: slow down when nothing is happening and nobody looks.
            let busy = model.agentsOpen || all.contains { $0.activity != .idle }
            nextPoll = Date().addingTimeInterval(busy ? 3 : 15)
            if model.t3Sessions != all { model.t3Sessions = all }
        }
    }
}
