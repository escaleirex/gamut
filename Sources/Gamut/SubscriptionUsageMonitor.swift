import Foundation
import GamutCore

/// Reads subscription limits from T3 Code's Claude logs and from the local Codex and Antigravity
/// CLIs, only while the usage tab or the resting island's ring needs them.
@MainActor
final class SubscriptionUsageMonitor {
    private let model: NotchModel
    private var timer: Timer?
    private var scanner = SubscriptionUsageScanner(
        directory: FileManager.default.homeDirectoryForCurrentUser.appending(
            path: ".t3/userdata/logs/provider"))
    private var cliAccounts: [String: AccountUsage] = [:]
    private var lastCLIProbe = Date.distantPast
    private var scanning = false
    private var scheduled: TimeInterval?

    init(model: NotchModel) {
        self.model = model
    }

    /// Fast while the usage tab shows the numbers, slow while only the island's ring needs
    /// them, and asleep when nothing does.
    func update() {
        let onUsageTab = model.agentsOpen && model.tab == .usage
        if onUsageTab {
            Task { await model.t3Control?.refreshRemoteAccounts() }
        }
        let interval: TimeInterval? =
            onUsageTab ? 20 : model.settings.alwaysShowStatus ? 120 : nil
        guard let interval else {
            timer?.invalidate()
            timer = nil
            scheduled = nil
            return
        }
        if scheduled == interval {
            if onUsageTab { scan() }
            return
        }
        timer?.invalidate()
        scheduled = interval
        scan()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.scan() }
        }
        timer?.tolerance = interval / 4
    }

    private func scan() {
        guard !scanning else { return }
        scanning = true
        let scanner = self.scanner
        let instances = model.providerInstances
        let onUsageTab = model.agentsOpen && model.tab == .usage
        let ringAccount = model.settings.statusAccount
        let ringNeedsCLI =
            !ringAccount.isEmpty
            && instances[ringAccount].map { $0.driver == "codex" || $0.driver == "antigravity" }
                ?? (ringAccount == "codex" || ringAccount == "antigravity")
        let probeCLI = (onUsageTab || ringNeedsCLI) && Date().timeIntervalSince(lastCLIProbe) >= 60
        let cachedCLI = cliAccounts
        Task {
            let result = await Task.detached(priority: .utility) {
                var scanner = scanner
                let logAccounts = scanner.scan()
                var cli = cachedCLI
                if probeCLI {
                    let fetched = await Self.probeLocalCLIs(instances: instances)
                    for (id, usage) in fetched { cli[id] = usage }
                }
                return (scanner, logAccounts, cli)
            }.value
            self.scanner = result.0
            if probeCLI {
                self.lastCLIProbe = Date()
                self.cliAccounts = result.2
            }
            var merged: [String: AccountUsage] = [:]
            for account in result.1 { merged[account.id] = account }
            for (id, account) in result.2 where account.asOf > merged[id]?.asOf ?? .distantPast {
                merged[id] = account
            }
            let accounts = merged.values.sorted { $0.id < $1.id }
            if model.subscriptionUsage != accounts { model.subscriptionUsage = accounts }
            scanning = false
        }
    }

    /// Queries local Codex (`codex app-server --stdio`) and Antigravity (`agy usage --json`)
    /// concurrently, only for instances that are enabled in T3 Code.
    private nonisolated static func probeLocalCLIs(
        instances: [String: ProviderInstance]
    ) async -> [String: AccountUsage] {
        let codexIDs = instances.values.filter { $0.driver == "codex" && $0.enabled }.map(\.id)
        let antigravityIDs = instances.values.filter { $0.driver == "antigravity" && $0.enabled }
            .map(\.id)
        return await withTaskGroup(of: AccountUsage?.self) { group in
            if let id = codexIDs.sorted().first {
                group.addTask { Self.probeCodex(id: id) }
            }
            if let id = antigravityIDs.sorted().first {
                group.addTask { Self.probeAntigravity(id: id) }
            }
            var found: [String: AccountUsage] = [:]
            for await usage in group {
                if let usage { found[usage.id] = usage }
            }
            return found
        }
    }

    /// Runs `codex app-server --stdio` for a single `account/rateLimits/read` JSON-RPC call.
    nonisolated static func probeCodex(id: String = "codex") -> AccountUsage? {
        guard let executable = findExecutable("codex") else { return nil }
        let process = Process()
        process.executableURL = executable
        process.arguments = ["app-server", "--stdio"]
        let input = Pipe()
        let output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let killer = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 8, execute: killer)
        defer {
            killer.cancel()
            try? input.fileHandleForWriting.close()
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
        }
        let writer = input.fileHandleForWriting
        let reader = output.fileHandleForReading
        let initRequest =
            #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"gamut","version":"1.0"}}}"#
            + "\n"
        let initialized = #"{"jsonrpc":"2.0","method":"initialized","params":{}}"# + "\n"
        let readLimits =
            #"{"jsonrpc":"2.0","id":2,"method":"account/rateLimits/read","params":{}}"#
            + "\n"
        writer.write(Data(initRequest.utf8))
        guard readLine(from: reader) != nil else { return nil }
        writer.write(Data((initialized + readLimits).utf8))
        while let line = readLine(from: reader) {
            guard line.contains("\"id\":2") || line.contains("\"id\": 2") else { continue }
            return SubscriptionUsage.parseCodex(data: Data(line.utf8), id: id, now: Date())
        }
        return nil
    }

    /// Runs `agy usage --json` and parses the quota response.
    nonisolated static func probeAntigravity(id: String = "antigravity") -> AccountUsage? {
        guard let executable = findExecutable("agy") else { return nil }
        let process = Process()
        process.executableURL = executable
        process.arguments = ["usage", "--json"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let killer = DispatchWorkItem { if process.isRunning { process.terminate() } }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 10, execute: killer)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        killer.cancel()
        guard process.terminationStatus == 0 else { return nil }
        return SubscriptionUsage.parseAntigravity(data: data, id: id, now: Date())
    }

    private nonisolated static func readLine(from handle: FileHandle) -> String? {
        var buffer = Data()
        while true {
            guard let byte = try? handle.read(upToCount: 1), !byte.isEmpty else {
                return buffer.isEmpty ? nil : String(decoding: buffer, as: UTF8.self)
            }
            if byte[0] == 0x0A { return String(decoding: buffer, as: UTF8.self) }
            buffer.append(byte)
        }
    }

    private nonisolated static func findExecutable(_ name: String) -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "\(home)/.local/bin/\(name)",
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "/usr/bin/\(name)",
        ]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }
}
