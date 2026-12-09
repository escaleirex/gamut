import AppKit
import GamutCore

/// Opens and focuses agent sessions in Terminal.
@MainActor
final class SessionLauncher {
    private let model: NotchModel

    init(model: NotchModel) {
        self.model = model
    }

    func start(_ agent: NewSession.Agent, in directory: String, prompt: String?) {
        guard
            let command = NewSession.shellCommand(
                directory: directory, prompt: prompt, agent: agent)
        else { return }
        var error: NSDictionary?
        NSAppleScript(source: NewSession.appleScript(command: command))?
            .executeAndReturnError(&error)
        if let error {
            let message = error[NSAppleScript.errorMessage] as? String ?? "unknown error"
            log.error("opening Terminal failed: \(message)")
            model.newSessionError = "Couldn't open Terminal: \(message)"
            return
        }
        model.newSessionPrompt = ""
        model.newSessionOpen = false
        // Terminal comes to the front; the panel would only sit over it.
        model.agentsOpen = false
    }

    /// Agents the user can start here. Terminal agents are looked up the way Terminal would find
    /// them: an interactive login shell, since a Dock app doesn't inherit the user's PATH.
    nonisolated static func installedAgents(t3Enabled: Bool) -> [NewSession.Agent] {
        NewSession.Agent.allCases.filter { agent in
            guard let command = agent.command else {
                return t3Enabled
                    && FileManager.default.isExecutableFile(atPath: T3CLI.executable.path)
            }
            return shellFinds(command)
        }
    }

    nonisolated private static func shellFinds(_ command: String) -> Bool {
        let process = Process()
        process.executableURL = URL(
            fileURLWithPath: ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh")
        process.arguments = ["-l", "-i", "-c", "command -v \(command)"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        // A slow shell profile must not hold the form up.
        DispatchQueue.global().asyncAfter(deadline: .now() + 5) {
            if process.isRunning { process.terminate() }
        }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    func focus(_ tab: TerminalTab) {
        guard tab.isLive,
            !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Terminal")
                .isEmpty
        else {
            model.terminalError = "This Terminal tab is no longer available."
            return
        }
        var error: NSDictionary?
        let result = NSAppleScript(source: tab.focusScript)?.executeAndReturnError(&error)
        if let error {
            let message = error[NSAppleScript.errorMessage] as? String ?? "Unknown error"
            log.error("focusing Terminal failed: \(message)")
            model.terminalError = "Couldn't focus Terminal: \(message)"
        } else if result?.booleanValue == true {
            model.agentsOpen = false
        } else {
            model.terminalError = "This Terminal tab is no longer available."
        }
    }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.prompt = "Stage"
        NSApp.activate()
        guard panel.runModal() == .OK else { return }
        model.stage(panel.urls)
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Choose"
        panel.message = "Folder to start the session in"
        NSApp.activate()
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.newSessionDirectory = url.path
    }
}
