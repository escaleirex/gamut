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
        let full = UsageWindow(key: "3p-5h", utilization: 0, resetsAt: nil, label: "5-hour")
        #expect(!full.isExpired(at: Date()))
        #expect(full.remaining(at: Date()) == 1)
        #expect(full.isFiveHour)
        #expect(full.title == "5-hour")
    }

    @Test func parsesCodexRateLimits() throws {
        let json = Data(
            #"""
            {"id":2,"result":{"rateLimits":{"limitId":"codex","primary":{"usedPercent":12,"windowDurationMins":300,"resetsAt":1797260525},"secondary":{"usedPercent":34,"windowDurationMins":10080,"resetsAt":1797847325}}}}
            """#.utf8)
        let now = Date(timeIntervalSince1970: 1_797_250_000)
        let usage = try #require(SubscriptionUsage.parseCodex(data: json, id: "codex", now: now))

        #expect(usage.id == "codex")
        #expect(usage.asOf == now)
        #expect(usage.windows.map(\.key) == ["five_hour", "seven_day"])
        #expect(usage.windows.map(\.title) == ["5-hour", "Weekly"])
        #expect(abs(usage.windows[0].utilization - 0.12) < 1e-9)
        #expect(abs(usage.windows[1].utilization - 0.34) < 1e-9)
        #expect(usage.windows[0].resetsAt == Date(timeIntervalSince1970: 1_797_260_525))
        #expect(SubscriptionUsage.parseCodex(data: Data("{}".utf8)) == nil)
    }

    @Test func parsesAntigravityQuota() throws {
        let json = Data(
            #"""
            {"status":"SUCCESS","command":{"name":"usage","data":{"groups":[
              {"name":"Gemini Models","buckets":[
                {"id":"gemini-weekly","window":"weekly","remaining_fraction":0.98,"reset_time":"2026-12-21T12:35:24Z"},
                {"id":"gemini-5h","window":"5h","remaining_fraction":0.93,"reset_time":"2026-12-14T17:35:24Z"}
              ]},
              {"name":"Claude and GPT models","buckets":[
                {"id":"3p-weekly","window":"weekly","remaining_fraction":1},
                {"id":"3p-5h","window":"5h","remaining_fraction":1}
              ]}
            ]}}}
            """#.utf8)
        let now = Date(timeIntervalSince1970: 1_797_250_000)
        let usage = try #require(
            SubscriptionUsage.parseAntigravity(data: json, id: "antigravity", now: now))

        #expect(usage.id == "antigravity")
        #expect(usage.windows.map(\.key) == ["gemini-5h", "gemini-weekly", "3p-5h", "3p-weekly"])
        #expect(usage.windows.map(\.title) == ["5-hour", "Weekly", "5-hour", "Weekly"])
        #expect(usage.windows[0].group == "Gemini Models")
        #expect(usage.windows[0].isFiveHour)
        #expect(abs(usage.windows[0].utilization - 0.07) < 1e-9)
        #expect(usage.windows[0].resetsAt != nil)
        #expect(usage.windows[2].group == "Claude and GPT models")
        #expect(usage.windows[2].resetsAt == nil)
        #expect(usage.windows[2].remaining(at: now) == 1)
        #expect(SubscriptionUsage.parseAntigravity(data: Data("{}".utf8)) == nil)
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

    @Test func mergesAccountsWithMatchingDriverAndDisplayNameAcrossMachines() {
        let now = Date(timeIntervalSince1970: 1_797_250_000)
        let local: [String: ProviderInstance] = [
            "claudeAgent": ProviderInstance(
                id: "claudeAgent", driver: "claudeAgent", displayName: "BLINT",
                accentColor: "#bdfe00"),
            "antigravity": ProviderInstance(
                id: "antigravity", driver: "antigravity", displayName: "Antigravity"),
            "disabled": ProviderInstance(
                id: "disabled", driver: "codex", displayName: "Codex", enabled: false),
        ]
        let reported = [
            AccountUsage(
                id: "antigravity",
                windows: [UsageWindow(key: "gemini-5h", utilization: 0.1, resetsAt: now)],
                asOf: now),
            AccountUsage(
                id: "claudeAgent",
                windows: [UsageWindow(key: "five_hour", utilization: 0.5, resetsAt: now)],
                asOf: now),
        ]
        let remote: [String: ProviderInstance] = [
            "pc:antigravity": ProviderInstance(
                id: "pc:antigravity", driver: "antigravity", displayName: " antigravity ",
                environment: "PT-DESCALEIRA"),
            "pc:claudeAgent": ProviderInstance(
                id: "pc:claudeAgent", driver: "claudeAgent", displayName: "Anturio",
                environment: "PT-DESCALEIRA"),
            "srv:claudeAgent": ProviderInstance(
                id: "srv:claudeAgent", driver: "claudeAgent", displayName: "Anturio",
                environment: "nevermind"),
        ]

        let cards = SubscriptionUsage.mergedAccounts(
            reported: reported, local: local, remote: remote)

        #expect(cards.map(\.instance.name) == ["Antigravity", "BLINT", "Anturio"])
        // Antigravity merged into the local card, keeping its local windows and adding the remote badge.
        #expect(cards[0].isLocal && cards[0].windows.count == 1)
        #expect(cards[0].remoteEnvironments == ["PT-DESCALEIRA"])
        // BLINT stayed local-only because the remote Claude account has a different name.
        #expect(cards[1].isLocal && cards[1].remoteEnvironments.isEmpty)
        // Two remote machines with the same "Anturio" Claude account merged into one remote card.
        #expect(!cards[2].isLocal && cards[2].windows.isEmpty)
        #expect(cards[2].remoteEnvironments == ["PT-DESCALEIRA", "nevermind"])
    }
}

@Suite struct ProviderInstanceTests {
    @Test func readsTheNameAndColorTheUserGaveAnAccount() throws {
        let settings = Data(
            #"""
            {"providerInstances":{
              "claudeAgent":{"driver":"claudeAgent"},
              "claude_work":{"driver":"claudeAgent","displayName":" Work ","accentColor":"#3b82f6"},
              "odd":{"driver":"codex","displayName":"","accentColor":"blue","enabled":false},
              "broken":"nope"}}
            """#.utf8)
        let known = T3Providers.instances(fromSettings: settings)

        #expect(known.count == 3)
        #expect(known["claude_work"]?.name == "Work")
        #expect(known["claude_work"]?.accentRGB == 0x3B82F6)
        #expect(known["claude_work"]?.enabled == true)
        #expect(known["claudeAgent"]?.name == "Claude")
        #expect(known["odd"]?.name == "Codex")
        #expect(known["odd"]?.accentRGB == nil)
        #expect(known["odd"]?.enabled == false)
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
