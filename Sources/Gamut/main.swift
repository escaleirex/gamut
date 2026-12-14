import AppKit
import GamutCore
import ServiceManagement

/// Absolute path of this executable, used as the hook command.
private func executablePath() -> String? {
    Bundle.main.executableURL?.resolvingSymlinksInPath().path
}

private func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("gamut: \(message)\n".utf8))
    exit(1)
}

let arguments = CommandLine.arguments.dropFirst()

private func hookProvider() -> AgentProvider {
    guard let name = arguments.dropFirst().first else { return .claude }
    guard let provider = AgentProvider(rawValue: name), arguments.count == 2 else {
        fail("expected provider claude, codex, cursor, copilot or antigravity")
    }
    return provider
}

switch arguments.first {
case "hook":
    // A hook must be silent and successful even when the app isn't running. Only an explicit
    // permission decision goes to stdout; an empty answer lets the agent show its own prompt.
    let input = FileHandle.standardInput.readDataToEndOfFile()
    let provider = arguments.dropFirst().first.flatMap(AgentProvider.init(rawValue:)) ?? .claude
    let terminalTab = TerminalTab.capture(environment: ProcessInfo.processInfo.environment)
    let answer = HookForwarder.run(
        input, from: provider, terminalTab: terminalTab, socketPath: GamutPaths.agentSocket.path)
    if !answer.isEmpty { FileHandle.standardOutput.write(answer) }
    exit(0)

case "install-hooks":
    guard let path = executablePath() else { fail("cannot resolve executable path") }
    let provider = hookProvider()
    do {
        try HookInstaller.install(
            executablePath: path, settingsURL: provider.hooksURL, provider: provider)
        print("Installed \(provider.name) hooks in \(provider.hooksURL.path)")
    } catch {
        fail("install failed: \(error)")
    }

case "uninstall-hooks":
    let provider = hookProvider()
    do {
        try HookInstaller.uninstall(settingsURL: provider.hooksURL, provider: provider)
        print("Removed Gamut hooks from \(provider.hooksURL.path)")
    } catch {
        fail("uninstall failed: \(error)")
    }

case "preview":
    guard let directory = arguments.dropFirst().first else { fail("usage: Gamut preview <dir>") }
    MainActor.assumeIsolated {
        do {
            try PreviewRenderer.render(to: URL(fileURLWithPath: directory))
        } catch {
            fail("preview failed: \(error)")
        }
    }

case "preview-gifs":
    guard let directory = arguments.dropFirst().first else {
        fail("usage: Gamut preview-gifs <dir>")
    }
    MainActor.assumeIsolated {
        do {
            try PreviewRenderer.renderGIFs(to: URL(fileURLWithPath: directory))
        } catch {
            fail("preview-gifs failed: \(error)")
        }
    }

case "settings-window":
    // Gamut settings-window [page]: only the Settings window, for screenshots of the real thing.
    let page = arguments.dropFirst().first.flatMap { name in
        SettingsView.Page.allCases.first { $0.rawValue.lowercased() == name.lowercased() }
    }
    MainActor.assumeIsolated { SettingsPreviewApp.run(page: page ?? .general) }

case "benchmark-usage":
    guard arguments.count <= 2, let records = Int(arguments.dropFirst().first ?? "25000"),
        (1...500_000).contains(records)
    else { fail("usage: Gamut benchmark-usage [record count, 1–500000]") }
    do {
        let result = try UsageBenchmark.run(records: records)
        for (label, sample) in [
            ("cold", result.cold), ("unchanged", result.unchanged), ("append", result.append),
        ] {
            print(
                "\(label) \(String(format: "%.2f", sample.milliseconds)) ms (\(sample.entries) usage entries)"
            )
        }
    } catch {
        fail("usage benchmark failed: \(error)")
    }

case "preview-snapshots":
    let update = arguments.dropFirst(2).first == "--update"
    guard let path = arguments.dropFirst().first, arguments.count == (update ? 3 : 2) else {
        fail("usage: Gamut preview-snapshots <reference> [--update]")
    }
    MainActor.assumeIsolated {
        do {
            try PreviewSnapshots.run(reference: URL(fileURLWithPath: path), update: update)
        } catch {
            fail("preview snapshot check failed: \(error)")
        }
    }

case "transcribe":
    // Gamut transcribe <16 kHz mono float32 .wav>: the local dictation pipeline without the key.
    guard let path = arguments.dropFirst().first,
        let wav = FileManager.default.contents(atPath: path),
        let marker = wav.range(of: Data("data".utf8))
    else { fail("usage: Gamut transcribe <file.wav>") }
    let pcm = wav[(marker.upperBound + 4)...]
    let samples = pcm.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    Task { @MainActor in
        let engine = LocalEngine()
        do {
            // Several models, separated by commas, are tried one after the other in the same
            // run: that is what switching models in the settings does.
            let speeches = (arguments.dropFirst(2).first ?? SpeechModel.defaultID).split(
                separator: ","
            )
            .map { SpeechModel.named(String($0)) }
            let cleanups = (arguments.dropFirst(3).first ?? CleanupModel.defaultID).split(
                separator: ","
            )
            .map { CleanupModel.named(String($0)) }
            let clock = ContinuousClock()
            for (speech, cleanup) in zip(speeches, cleanups) {
                try await engine.prepare(speech: speech, cleanup: cleanup) { print($0) }
                var raw = ""
                let heard = try await clock.measure {
                    raw = try await engine.transcribe(samples, using: speech)
                }
                print("[\(speech.id)] raw: \(raw)   [\(heard)]")
                for label in ["first", "warm"] {
                    var cleaned: String?
                    let took = await clock.measure {
                        cleaned = await engine.clean(raw, using: cleanup)
                    }
                    print("[\(cleanup.id)] \(label): \(cleaned ?? "(unavailable)")   [\(took)]")
                }
            }
        } catch {
            print("failed: \(error.localizedDescription)")
        }
        engine.stop()
        exit(0)
    }
    RunLoop.main.run()

case "diag":
    guard arguments.count == 1 else { fail("usage: Gamut diag") }
    for provider in AgentProvider.hooked {
        let installed = HookInstaller.isInstalled(
            settingsURL: provider.hooksURL, provider: provider)
        print("\(provider.name) hooks: \(installed ? "installed" : "not installed")")
    }
    print("T3 Code server: \(T3CLI.serverRunning() ? "running" : "not running")")
    print("T3 Code projects found: \(T3CLI.projectRoots().count)")
    let t3Snapshot = T3CLI.snapshot()
    print("T3 Code settled threads: \(t3Snapshot.settled)")
    for session in t3Snapshot.sessions {
        print(
            "  T3 thread: \(session.activity.summary) – \(session.projectName)  messages: \(T3Threads.threadID(of: session).map { T3CLI.conversation(threadID: $0).messages.count } ?? -1)"
        )
    }
    var scanner = SubscriptionUsageScanner(
        directory: FileManager.default.homeDirectoryForCurrentUser.appending(
            path: ".t3/userdata/logs/provider"))
    var reported = scanner.scan()
    if let codex = SubscriptionUsageMonitor.probeCodex() { reported.append(codex) }
    if let agy = SubscriptionUsageMonitor.probeAntigravity() { reported.append(agy) }
    for account in reported {
        let windows = account.windows.map {
            let prefix = $0.group.map { "\($0) " } ?? ""
            return "\(prefix)\($0.title) \(Int($0.remaining(at: Date()) * 100))% left"
        }
        print("Usage \(account.id): \(windows.joined(separator: ", ")) as of \(account.asOf)")
    }
    print(
        "Launch at login: \(SMAppService.mainApp.status == .notFound ? (LoginAgent.isInstalled() ? "LaunchAgent installed" : "off") : "\(SMAppService.mainApp.status)")"
    )
    do {
        if let diagnostics = try HookDiagnostics.fetch(socketPath: GamutPaths.agentSocket.path) {
            print("Agent socket: reachable")
            print(
                "Accessibility: \(diagnostics.accessibilityGranted == true ? "granted" : "unavailable")"
            )
            print("Recent hook events: \(diagnostics.events.count)")
            let formatter = ISO8601DateFormatter()
            for event in diagnostics.events {
                print(
                    "  \(formatter.string(from: event.receivedAt))  \(event.provider)  \(event.name)"
                )
            }
        } else {
            print("Agent socket: no diagnostic response")
        }
    } catch {
        print("Agent socket diagnostics unavailable: \(error)")
    }

case nil:
    MainActor.assumeIsolated {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

case let other?:
    fail(
        "unknown command \(other); expected hook, install-hooks, uninstall-hooks, preview, preview-gifs, benchmark-usage, preview-snapshots or diag"
    )
}
