import Foundation
import Testing

@testable import GamutCore

private func line(
    five: Double, week: Double, at stamp: String = "2026-12-09T11:37:46.599Z",
    instance: String = "claudeAgent", type: String = "rate_limit_event"
) -> String {
    """
    [\(stamp)] NTIVE: {"provider":"claudeAgent","providerSessionId":"provider-session:provider-instance:\(instance):thread:t:s","event":{"payload":{"type":"\(type)","rate_limit_info":{"status":"allowed","unifiedWindows":{"five_hour":{"utilization":\(five),"resetsAt":1796830800,"status":"allowed"},"seven_day":{"utilization":\(week),"resetsAt":1796914800,"status":"allowed"}}},"written_at":"\(stamp)"}}}
    """
}

@Suite struct SubscriptionUsageTests {
    @Test func readsBothWindowsOfAnAccount() throws {
        let usage = try #require(SubscriptionUsage.parse(line: line(five: 0.29, week: 0.05)))

        #expect(usage.id == "claudeAgent")
        #expect(usage.windows.map(\.key) == ["five_hour", "seven_day"])
        #expect(usage.windows.map(\.title) == ["5-hour", "Weekly"])
        #expect(usage.windows[0].utilization == 0.29)
        #expect(usage.windows[0].resetsAt == Date(timeIntervalSince1970: 1_796_830_800))
        #expect(usage.asOf == Date(timeIntervalSince1970: 1_796_816_266.599))
    }

    @Test func ignoresOtherEventsAndGarbage() {
        #expect(SubscriptionUsage.parse(line: line(five: 0.1, week: 0.1, type: "assistant")) == nil)
        #expect(SubscriptionUsage.parse(line: "[x] NTIVE: {not json rate_limit_event") == nil)
        #expect(SubscriptionUsage.parse(line: "") == nil)
    }

    @Test func aWindowThatResetIsEmptyAgain() {
        let window = UsageWindow(
            key: "five_hour", utilization: 0.9, resetsAt: Date(timeIntervalSince1970: 100))

        #expect(window.used(at: Date(timeIntervalSince1970: 50)) == 0.9)
        #expect(window.used(at: Date(timeIntervalSince1970: 200)) == 0)
        #expect(abs(window.remaining(at: Date(timeIntervalSince1970: 50)) - 0.1) < 1e-9)
        #expect(window.remaining(at: Date(timeIntervalSince1970: 200)) == 1)
        #expect(
            UsageWindow(key: "x", utilization: 1.7, resetsAt: .distantFuture).used(at: Date()) == 1)
    }

    @Test func scannerKeepsTheNewestReportPerAccountAcrossLogs() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let now = Date()
        // T3's logs carry milliseconds, which the parser requires.
        let format = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        let stamp = now.formatted(format)
        let older = now.addingTimeInterval(-3600).formatted(format)
        try [
            line(five: 0.2, week: 0.1, at: older), "{\"unrelated\":true}",
            line(five: 0.4, week: 0.1, at: stamp),
            line(five: 0.5, week: 0.2, at: older, instance: "other"),
        ].joined(separator: "\n").write(
            to: directory.appending(path: "events.a.log"), atomically: true, encoding: .utf8)
        var scanner = SubscriptionUsageScanner(directory: directory)

        let accounts = scanner.scan(now: now)

        #expect(accounts.map(\.id) == ["claudeAgent", "other"])
        #expect(accounts[0].windows[0].utilization == 0.4)
        #expect(accounts[1].windows[0].utilization == 0.5)
    }

    @Test func staleLogsAreIgnored() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try line(five: 0.2, week: 0.1).write(
            to: directory.appending(path: "events.a.log"), atomically: true, encoding: .utf8)
        var scanner = SubscriptionUsageScanner(directory: directory)

        #expect(scanner.scan(now: Date().addingTimeInterval(30 * 24 * 3600)).isEmpty)
    }
}

@Suite struct ProviderInstanceTests {
    @Test func readsTheNameAndColorTheUserGaveAnAccount() throws {
        let settings = Data(
            #"""
            {"providerInstances":{
              "claudeAgent":{"driver":"claudeAgent"},
              "claude_work":{"driver":"claudeAgent","displayName":" Work ","accentColor":"#3b82f6"},
              "odd":{"driver":"codex","displayName":"","accentColor":"blue"},
              "broken":"nope"}}
            """#.utf8)
        let known = T3Providers.instances(fromSettings: settings)

        #expect(known.count == 3)
        #expect(known["claude_work"]?.name == "Work")
        #expect(known["claude_work"]?.accentRGB == 0x3B82F6)
        #expect(known["claudeAgent"]?.name == "Claude")
        #expect(known["odd"]?.name == "Codex")
        #expect(known["odd"]?.accentRGB == nil)
        // An instance the settings don't list is a built-in one: its id is its driver.
        #expect(T3Providers.instance("claudeAgent", in: [:]).name == "Claude")
        #expect(T3Providers.instances(fromSettings: Data("garbage".utf8)).isEmpty)
    }

    @Test func modelsReadInWords() {
        #expect(T3Providers.modelName("claude-sonnet-5-5") == "Sonnet 5.5")
        #expect(T3Providers.modelName("claude-opus-5") == "Opus 5")
        #expect(T3Providers.modelName("claude-haiku-4-5-20251001") == "Haiku 4.5")
        #expect(T3Providers.modelName("gpt-5.1-codex") == "gpt-5.1-codex")
        #expect(T3Providers.modelName("claude") == "claude")
    }
}

@Suite struct EffortTests {
    @Test func readsTheEffortOption() {
        let json = #"[{"id":"effort","value":"medium"},{"id":"fastMode","value":false}]"#
        #expect(T3Providers.effort(fromOptions: json) == "medium")
        #expect(
            T3Providers.effort(fromOptions: #"[{"id":"reasoningEffort","value":"high"}]"#) == "high"
        )
    }

    @Test func missingOrBrokenOptionsHaveNoEffort() {
        #expect(T3Providers.effort(fromOptions: "") == nil)
        #expect(T3Providers.effort(fromOptions: "[]") == nil)
    }
}
