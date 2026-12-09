import ServiceManagement
import Testing

@testable import GamutCore

@Test func launchAtLoginUsesTheSystemRegistrationState() {
    #expect(LaunchAtLogin(.notRegistered) == .off)
    #expect(LaunchAtLogin(.enabled) == .on)
    #expect(LaunchAtLogin(.requiresApproval) == .needsApproval)
    #expect(LaunchAtLogin(.notFound) == .unavailable)
}

@Test func launchAtLoginOnlyChangesARegistrationWhenNeeded() {
    #expect(LaunchAtLogin.off.change(to: true) == .register)
    #expect(LaunchAtLogin.off.change(to: false) == nil)
    #expect(LaunchAtLogin.on.change(to: true) == nil)
    #expect(LaunchAtLogin.on.change(to: false) == .unregister)
    #expect(LaunchAtLogin.unavailable.change(to: true) == nil)
    #expect(LaunchAtLogin.unavailable.change(to: false) == nil)
}

@Test func pendingLoginItemApprovalCanBeCancelled() {
    let pending = LaunchAtLogin(.requiresApproval)
    #expect(pending.isRequested)
    #expect(pending.change(to: false) == .unregister)
    #expect(pending.change(to: true) == nil)
}

@Test func loginAgentOpensTheAppAtLoad() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }

    try LoginAgent.install(appPath: "/Applications/Gamut.app", in: directory)
    let plist =
        try PropertyListSerialization.propertyList(
            from: Data(contentsOf: LoginAgent.url(in: directory)), format: nil) as? [String: Any]

    #expect(LoginAgent.isInstalled(in: directory))
    #expect(plist?["RunAtLoad"] as? Bool == true)
    #expect(
        plist?["ProgramArguments"] as? [String] == [
            "/usr/bin/open", "-a", "/Applications/Gamut.app",
        ])

    try LoginAgent.remove(in: directory)
    #expect(!LoginAgent.isInstalled(in: directory))
}
