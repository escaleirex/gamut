import Foundation
import Testing

@testable import GamutCore

@Test func cursorEventsUseConversationIdentityAndWorkspaceRoot() throws {
    let input = Data(
        #"{"conversation_id":"same","generation_id":"turn","hook_event_name":"beforeSubmitPrompt","workspace_roots":["/tmp/project"],"user_email":"test@example.org","transcript_path":"/tmp/cursor-history.jsonl"}"#
            .utf8)
    let forwarded = try AgentEvent.forwardedPayload(input, from: .cursor)
    let event = try AgentEvent.decode(forwarded)
    #expect(event.provider == .cursor)
    #expect(event.kind == .userPromptSubmit)
    #expect(event.sessionKey == "cursor:same")
    #expect(event.cwd == "/tmp/project")
    #expect(event.transcriptPath == nil)
    #expect(!String(decoding: forwarded, as: UTF8.self).contains("test@example.org"))

    let copilot = try AgentEvent.decode(
        AgentEvent.forwardedPayload(
            Data(
                #"{"session_id":"same","hook_event_name":"PreToolUse","tool_name":"Bash","cwd":"/tmp/project"}"#
                    .utf8),
            from: .copilot))
    #expect(copilot.sessionKey == "copilot:same")
    #expect(copilot.kind == .preToolUse)
}

@Test func extraProviderHookFilesPreserveExistingCommands() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let cursor = directory.appending(path: "cursor.json")
    try Data(#"{"version":1,"hooks":{"postToolUse":[{"command":"personal-hook"}]}}"#.utf8)
        .write(to: cursor)
    try HookInstaller.install(
        executablePath: "/Applications/Gamut.app/hook", settingsURL: cursor, provider: .cursor)
    #expect(HookInstaller.isInstalled(settingsURL: cursor, provider: .cursor))
    #expect(
        !HookInstaller.needsUpdate(
            settingsURL: cursor, executablePath: "/Applications/Gamut.app/hook",
            provider: .cursor))
    let output = try String(contentsOf: cursor, encoding: .utf8)
    #expect(output.contains("personal-hook"))
    #expect(output.contains("hook cursor"))
    #expect(!output.contains("preToolUse"))
    try HookInstaller.uninstall(settingsURL: cursor, provider: .cursor)
    #expect(!HookInstaller.isInstalled(settingsURL: cursor, provider: .cursor))
    #expect(try String(contentsOf: cursor, encoding: .utf8).contains("personal-hook"))

    let copilot = directory.appending(path: "copilot.json")
    try HookInstaller.install(
        executablePath: "/Applications/Gamut.app/hook", settingsURL: copilot, provider: .copilot)
    let config = try String(contentsOf: copilot, encoding: .utf8)
    #expect(config.contains("PreToolUse"))
    #expect(config.contains("hook copilot || true"))
    #expect(config.contains("timeoutSec"))
    try HookInstaller.uninstall(settingsURL: copilot, provider: .copilot)
    #expect(!HookInstaller.isInstalled(settingsURL: copilot, provider: .copilot))
}

@Test func antigravityPayloadMapsToSessionEvents() throws {
    let input = Data(
        #"{"conversationId":"c1","hookEventName":"PostToolUse","cwd":"","workspacePaths":["/tmp/project"],"transcriptPath":"/tmp/t.jsonl","toolCall":{"id":"1","name":"run_command","args":{"CommandLine":"ls"}},"stepIdx":2,"error":""}"#
            .utf8)
    let event = try AgentEvent.decode(AgentEvent.forwardedPayload(input, from: .antigravity))
    #expect(event.sessionKey == "antigravity:c1")
    #expect(event.kind == .postToolUse)
    #expect(event.cwd == "/tmp/project")
    #expect(event.toolName == "run_command")
    #expect(event.toolInput?["CommandLine"]?.value == "ls")
    #expect(event.transcriptPath == nil)
}

@Test func antigravityHooksKeepOtherEntriesAndAnswerWithJSON() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appending(path: "config/hooks.json")
    try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(#"{"mine":{"Stop":[{"command":"personal"}]}}"#.utf8).write(to: file)
    try HookInstaller.install(
        executablePath: "/App/Gamut", settingsURL: file, provider: .antigravity)
    #expect(HookInstaller.isInstalled(settingsURL: file, provider: .antigravity))
    #expect(
        !HookInstaller.needsUpdate(
            settingsURL: file, executablePath: "/App/Gamut", provider: .antigravity))
    #expect(
        HookInstaller.needsUpdate(
            settingsURL: file, executablePath: "/Other/Gamut", provider: .antigravity))
    let output = try String(contentsOf: file, encoding: .utf8)
    #expect(output.contains("personal") && output.contains("hook antigravity"))
    #expect(!output.contains("PreToolUse"))
    try HookInstaller.uninstall(settingsURL: file, provider: .antigravity)
    #expect(!HookInstaller.isInstalled(settingsURL: file, provider: .antigravity))
    #expect(try String(contentsOf: file, encoding: .utf8).contains("personal"))
    #expect(
        HookForwarder.run(
            Data(#"{"conversationId":"c","hookEventName":"Stop"}"#.utf8), from: .antigravity,
            socketPath: "/nonexistent.sock") == Data("{}".utf8))
}

@Test func dictationKeepsWhateverTheIslandWasShowing() {
    #expect(Dictation.Band.resolve(musicPlaying: true, agentsActive: true) == .music)
    #expect(Dictation.Band.resolve(musicPlaying: true, agentsActive: false) == .music)
    #expect(Dictation.Band.resolve(musicPlaying: false, agentsActive: true) == .agents)
    #expect(Dictation.Band.resolve(musicPlaying: false, agentsActive: false) == .none)
}
