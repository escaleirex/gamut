import Foundation
import Testing

@testable import GamutCore

@Test func hiddenWhenNothingPlays() {
    let mode = NotchMode.resolve(
        current: .hidden, isPlaying: false, hasTrack: true, isHovering: true, agentsOpen: false)

    #expect(mode == .hidden)
}

@Test func compactWhilePlayingAndExpandsOnHover() {
    let compact = NotchMode.resolve(
        current: .hidden, isPlaying: true, hasTrack: true, isHovering: false, agentsOpen: false)
    let expanded = NotchMode.resolve(
        current: compact, isPlaying: true, hasTrack: true, isHovering: true, agentsOpen: false)

    #expect(compact == .compact)
    #expect(expanded == .expanded)
}

@Test func expandedSurvivesPauseUntilPointerLeaves() {
    let paused = NotchMode.resolve(
        current: .expanded, isPlaying: false, hasTrack: true, isHovering: true, agentsOpen: false)
    let left = NotchMode.resolve(
        current: paused, isPlaying: false, hasTrack: true, isHovering: false, agentsOpen: false)

    #expect(paused == .expanded)
    #expect(left == .hidden)
}

@Test func agentsPanelWinsOverMusic() {
    let mode = NotchMode.resolve(
        current: .compact, isPlaying: true, hasTrack: true, isHovering: true, agentsOpen: true)

    #expect(mode == .agents)
}

@Suite struct PanelClickTests {
    @Test func onlyTakesClicksOverTheVisibleIsland() {
        for mode in [NotchMode.expanded, .agents, .permission] {
            #expect(mode.capturesClicks(pointerOverIsland: true))
            // The transparent margin around the island must not swallow clicks.
            #expect(!mode.capturesClicks(pointerOverIsland: false))
        }
        for mode in [NotchMode.hidden, .compact] {
            #expect(!mode.capturesClicks(pointerOverIsland: true))
        }
    }
}

@Suite struct StatusModeTests {
    private func resolve(
        playing: Bool = false, signal: AttentionTracker.Signal? = nil, showStatus: Bool = true,
        agentsOpen: Bool = false
    ) -> NotchMode {
        NotchMode.resolve(
            current: .hidden, isPlaying: playing, hasTrack: playing, isHovering: false,
            agentsOpen: agentsOpen, signal: signal, showStatus: showStatus)
    }

    @Test func idleIslandKeepsItsCountsOnlyWhenAsked() {
        #expect(resolve() == .status)
        #expect(resolve(showStatus: false) == .hidden)
    }

    @Test func musicAndPanelStillWin() {
        #expect(resolve(playing: true) == .compact)
        #expect(resolve(agentsOpen: true) == .agents)
    }

    @Test func statusNeverCapturesClicks() {
        // It sits over the menu bar, so clicks there must reach the apps underneath.
        #expect(!NotchMode.status.capturesClicks(pointerOverIsland: true))
    }
}

@Suite struct HoverDwellTests {
    private let start = Date(timeIntervalSince1970: 1000)

    /// Feeds the pointer state at `seconds` after the start and returns what fired.
    private func fires(
        _ dwell: inout HoverDwell, inside: Bool, at seconds: TimeInterval
    ) -> Bool {
        dwell.update(isInside: inside, now: start.addingTimeInterval(seconds))
    }

    @Test func firesOncePerVisitAfterTheDelay() {
        var dwell = HoverDwell()
        let results = [
            fires(&dwell, inside: true, at: 0), fires(&dwell, inside: true, at: 0.05),
            fires(&dwell, inside: true, at: 0.2), fires(&dwell, inside: true, at: 1),
            fires(&dwell, inside: false, at: 2), fires(&dwell, inside: true, at: 3),
            fires(&dwell, inside: true, at: 3.2),
        ]

        #expect(results == [false, false, true, false, false, false, true])
    }

    @Test func aPassingPointerNeverFires() {
        var dwell = HoverDwell()
        let results = [
            fires(&dwell, inside: true, at: 0), fires(&dwell, inside: false, at: 0.08),
            fires(&dwell, inside: true, at: 0.1),
        ]

        #expect(results == [false, false, false])
    }
}

@Suite struct StatusLayoutTests {
    @Test func growsWithContent() {
        let quiet = StatusLayout.earWidth(working: 0, waiting: 0, done: 0, percent: nil)
        let busy = StatusLayout.earWidth(working: 12, waiting: 3, done: 4, percent: 100)
        #expect(quiet < busy)
        #expect(quiet >= StatusLayout.minEar)
    }

    @Test func privacyShrinksToMinimum() {
        let ear = StatusLayout.earWidth(
            working: 3, waiting: 1, done: 2, percent: 40, privacy: true)
        #expect(ear == StatusLayout.minEar)
    }

    @Test func externalDisplayPillsSkipTheHardwareNotchGap() {
        let pill = StatusLayout.statusPillWidth(working: 2, waiting: 1, done: 3, percent: 47)
        let notchBand =
            185 + StatusLayout.earWidth(working: 2, waiting: 1, done: 3, percent: 47) * 2
        #expect(pill < notchBand / 2)
        #expect(
            StatusLayout.statusPillWidth(
                working: 2, waiting: 1, done: 3, percent: 47, privacy: true)
                < pill)

        let musicOnly = StatusLayout.compactPillWidth(
            agentsActive: false, working: 0, waiting: 0, done: 0, percent: nil)
        let withAgents = StatusLayout.compactPillWidth(
            agentsActive: true, working: 2, waiting: 1, done: 3, percent: 47)
        #expect(musicOnly < 120)
        #expect(withAgents > musicOnly && withAgents < 260)
    }
}

@Suite struct AgentsActiveTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    @Test func workingOrWaitingAlwaysCounts() {
        #expect(
            StatusLayout.agentsActive(working: true, waiting: false, lastActivity: nil, now: now))
        #expect(
            StatusLayout.agentsActive(
                working: false, waiting: true, lastActivity: now.addingTimeInterval(-9999),
                now: now))
    }

    @Test func quietForTooLongHidesThem() {
        let recent = now.addingTimeInterval(-60)
        let old = now.addingTimeInterval(-3600)
        #expect(
            StatusLayout.agentsActive(
                working: false, waiting: false, lastActivity: recent, now: now))
        #expect(
            !StatusLayout.agentsActive(working: false, waiting: false, lastActivity: old, now: now))
        #expect(
            !StatusLayout.agentsActive(working: false, waiting: false, lastActivity: nil, now: now))
    }
}

@Suite struct DictatingModeTests {
    @Test func dictationOpensTheIslandUnlessTheAgentsPanelIs() {
        let dictating = NotchMode.resolve(
            current: .hidden, isPlaying: true, hasTrack: true, isHovering: false,
            agentsOpen: false, dictating: true)
        #expect(dictating == .dictating)
        let agents = NotchMode.resolve(
            current: .hidden, isPlaying: false, hasTrack: false, isHovering: false,
            agentsOpen: true, dictating: true)
        #expect(agents == .agents)
    }
}
