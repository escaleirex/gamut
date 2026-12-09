import Foundation
import Testing

@testable import GamutCore

private let command = HookInstaller.command(executablePath: "/Apps/Gamut")

@Test func quotesExecutablePath() {
    #expect(
        HookInstaller.command(executablePath: "/a b/it's/Gamut")
            == #"'/a b/it'\''s/Gamut' hook # gamut"#)
}

@Test func installAddsEveryEventAndKeepsUserHooks() throws {
    let userGroup: [String: Any] = ["hooks": [["type": "command", "command": "say hi"]]]
    let settings: [String: Any] = ["model": "opus", "hooks": ["Stop": [userGroup]]]

    let result = HookInstaller.installing(into: settings, command: command)

    #expect(result["model"] as? String == "opus")
    let hooks = try #require(result["hooks"] as? [String: Any])
    #expect(hooks.count == HookInstaller.events.count)
    let stop = try #require(hooks["Stop"] as? [[String: Any]])
    #expect(stop.count == 2)
    let pre = try #require(hooks["PreToolUse"] as? [[String: Any]])
    #expect(pre.first?["matcher"] as? String == "*")
    // The hook waits for an answer from the island, so it needs more than the usual 5 s.
    let permission = try #require(hooks["PermissionRequest"] as? [[String: Any]])
    let entry = try #require((permission.first?["hooks"] as? [[String: Any]])?.first)
    #expect((entry["timeout"] as? Int ?? 0) > HookInstaller.permissionWait)
}

@Test func hooksMissingAnEventNeedAnUpdate() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appending(path: "settings.json")
    var settings = HookInstaller.installing(into: [:], command: command)
    var hooks = try #require(settings["hooks"] as? [String: Any])
    hooks["PermissionRequest"] = nil
    settings["hooks"] = hooks
    try JSONSerialization.data(withJSONObject: settings).write(to: url)

    #expect(HookInstaller.needsUpdate(settingsURL: url, executablePath: "/Apps/Gamut"))
    try HookInstaller.install(executablePath: "/Apps/Gamut", settingsURL: url)
    #expect(!HookInstaller.needsUpdate(settingsURL: url, executablePath: "/Apps/Gamut"))
}

@Test func installIsIdempotent() throws {
    let once = HookInstaller.installing(into: [:], command: command)
    let twice = HookInstaller.installing(into: once, command: command)

    let hooks = try #require(twice["hooks"] as? [String: Any])
    #expect((hooks["Stop"] as? [Any])?.count == 1)
}

@Test func removeRestoresOriginalSettings() throws {
    let userGroup: [String: Any] = ["hooks": [["type": "command", "command": "say hi"]]]
    let settings: [String: Any] = ["hooks": ["Stop": [userGroup]]]

    let restored = HookInstaller.removing(
        from: HookInstaller.installing(into: settings, command: command))

    let original = try JSONSerialization.data(withJSONObject: settings, options: .sortedKeys)
    let roundTrip = try JSONSerialization.data(withJSONObject: restored, options: .sortedKeys)
    #expect(original == roundTrip)
    #expect(
        HookInstaller.removing(from: HookInstaller.installing(into: [:], command: command)).isEmpty)
}

@Test func installWritesFileWithBackup() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appending(path: "settings.json")
    try Data(#"{"model":"opus"}"#.utf8).write(to: url)

    try HookInstaller.install(executablePath: "/Apps/Gamut", settingsURL: url)

    #expect(HookInstaller.isInstalled(settingsURL: url))
    #expect(FileManager.default.fileExists(atPath: url.path + ".gamut-backup"))
    try HookInstaller.uninstall(settingsURL: url)
    #expect(!HookInstaller.isInstalled(settingsURL: url))
}

@Test func rejectsNonObjectSettings() throws {
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: url) }
    try Data("[1]".utf8).write(to: url)

    #expect(throws: HookInstaller.InstallError.settingsNotAnObject) {
        try HookInstaller.install(executablePath: "/x", settingsURL: url)
    }
}

@Test func detectsHooksFromAnotherCopy() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appending(path: "settings.json")

    try HookInstaller.install(executablePath: "/dev/build/Gamut", settingsURL: url)

    #expect(
        HookInstaller.needsUpdate(
            settingsURL: url, executablePath: "/Applications/Gamut.app/Contents/MacOS/Gamut"))
    #expect(!HookInstaller.needsUpdate(settingsURL: url, executablePath: "/dev/build/Gamut"))
}

@Test func hooksFromBeforeTheRenameAreStillOurs() throws {
    let old: [String: Any] = [
        "hooks": [
            "Stop": [
                ["hooks": [["type": "command", "command": "'/Apps/Spectrum' hook # spectrum"]]]
            ]
        ]
    ]

    let installed = HookInstaller.installing(into: old, command: command)
    let stop = try #require((installed["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]])

    // The old entry is replaced, not duplicated next to the new one.
    #expect(stop.count == 1)
}
