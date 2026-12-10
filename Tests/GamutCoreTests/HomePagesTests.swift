import Foundation
import Testing

@testable import GamutCore

@Suite struct ClipboardTests {
    @Test func tellsLinksColorsAndText() {
        #expect(ClipKind.of("https://example.com/quarterly-plan") == .link)
        #expect(ClipKind.of("#5E5CE6") == .color)
        #expect(ClipKind.of("#fff") == .color)
        #expect(ClipKind.of("see https://example.com now") == .text)
        #expect(ClipKind.of("#12345") == .text)
    }

    @Test func aRepeatedCopyMovesToTheTopAndKeepsItsPin() {
        var history = ClipboardHistory()
        history.add(ClipItem(text: "a"))
        history.add(ClipItem(text: "b"))
        history.togglePin(history.items[1].id)
        history.add(ClipItem(text: "a"))
        #expect(history.items.map(\.text) == ["a", "b"])
        #expect(history.items[0].pinned)
    }

    @Test func clearKeepsPinsAndTheLimitSparesThem() {
        var history = ClipboardHistory()
        history.add(ClipItem(text: "keep"))
        history.togglePin(history.items[0].id)
        for i in 0..<(ClipboardHistory.limit + 5) { history.add(ClipItem(text: "n\(i)")) }
        #expect(history.items.count == ClipboardHistory.limit)
        #expect(history.items.contains { $0.text == "keep" })
        history.clear()
        #expect(history.items.map(\.text) == ["keep"])
    }

    @Test func searchIgnoresCase() {
        var history = ClipboardHistory()
        history.add(ClipItem(text: "Design review notes"))
        history.add(ClipItem(text: "other"))
        #expect(history.matching("DESIGN").count == 1)
        #expect(history.matching("  ").count == 2)
    }
}

@Suite struct CountdownTests {
    @Test func countsDownPausesAndResumes() {
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        var timer = Countdown()
        #expect(timer.isIdle && Countdown.format(timer.remaining(at: t0)) == "--:--")
        timer.start(300, now: t0)
        #expect(timer.remaining(at: t0.addingTimeInterval(60)) == 240)
        timer.pause(now: t0.addingTimeInterval(60))
        #expect(timer.remaining(at: t0.addingTimeInterval(500)) == 240)
        timer.resume(now: t0.addingTimeInterval(500))
        #expect(timer.remaining(at: t0.addingTimeInterval(560)) == 180)
        #expect(timer.hasFinished(at: t0.addingTimeInterval(900)))
    }

    @Test func formatsMinutesAndHours() {
        #expect(Countdown.format(65) == "1:05")
        #expect(Countdown.format(3725) == "1:02:05")
        #expect(Countdown.format(0.2) == "0:01")
    }
}

@Suite struct AgendaTests {
    private let now = Date(timeIntervalSinceReferenceDate: 1000)

    @Test func picksTheRunningEventThenTheNext() {
        let past = AgendaEvent(id: "p", title: "Past", start: now - 7200, end: now - 3600)
        let running = AgendaEvent(id: "r", title: "Review", start: now - 900, end: now + 2760)
        let later = AgendaEvent(id: "l", title: "1:1", start: now + 4000, end: now + 5000)
        let picked = Agenda.upcoming([later, past, running], now: now)
        #expect(picked.map(\.id) == ["r", "l"])
        #expect(Agenda.isRunning(running, at: now))
        #expect(!Agenda.isRunning(later, at: now))
        #expect(running.minutesLeft(at: now) == 46)
        #expect(abs(running.progress(at: now) - 900.0 / 3660) < 0.001)
    }

    @Test func findsAVideoCallLink() {
        let notes = "Agenda\nJoin: https://us02web.zoom.us/j/123456?pwd=abc and be early"
        #expect(Agenda.meetingLink(in: [nil, "Room 4", notes])?.host == "us02web.zoom.us")
        #expect(Agenda.meetingLink(in: ["https://meet.google.com/abc-defg-hij"]) != nil)
        #expect(Agenda.meetingLink(in: ["https://example.com/zoom.us"]) == nil)
    }
}

@Suite struct ForecastTests {
    private let json = Data(
        """
        {"utc_offset_seconds":32400,
         "current":{"temperature_2m":51.6,"weather_code":63},
         "hourly":{"time":["2026-10-03T18:00","2026-10-03T19:00"],
                   "temperature_2m":[51.6,52.2],"weather_code":[63,61]},
         "daily":{"time":["2026-10-03","2026-10-04"],"weather_code":[63,3],
                  "temperature_2m_max":[56.1,64.4],"temperature_2m_min":[50.9,53.0]}}
        """.utf8)

    @Test func readsTheForecast() throws {
        let forecast = try #require(Forecast(json: json))
        #expect(forecast.temperature == 52)
        #expect(forecast.hours.map(\.temperature) == [52, 52])
        #expect(forecast.high == 56 && forecast.low == 51)
        #expect(Forecast.describe(forecast.code).label == "Rain")
    }

    @Test func rejectsOtherJSON() {
        #expect(Forecast(json: Data("{}".utf8)) == nil)
    }

    @Test func asksInTheUsersUnit() {
        let url = Forecast.url(latitude: 35.6762, longitude: 139.6503, fahrenheit: true)?
            .absoluteString
        #expect(url?.contains("temperature_unit=fahrenheit") == true)
        #expect(url?.contains("latitude=35.676") == true)
    }
}

@Suite struct SystemLoadTests {
    @Test func loadIsTheBusyShareBetweenSamples() {
        let a = CPUTicks(busy: 100, idle: 100)
        let b = CPUTicks(busy: 175, idle: 125)
        #expect(b.load(since: a) == 0.75)
        #expect(a.load(since: a) == 0)
    }

    @Test func historyKeepsTheLastSamples() {
        var history = LoadHistory()
        for i in 0..<(LoadHistory.capacity + 5) { history.add(Double(i) / 100) }
        #expect(history.values.count == LoadHistory.capacity)
        #expect(history.values.first == 0.05)
        history.add(3)
        #expect(history.values.last == 1)
    }
}

@Suite struct LyricsIndexTests {
    @Test func findsTheLineBeingSung() throws {
        let lyrics = try #require(Lyrics(lrc: "[00:05.00]one\n[00:10.00]two\n[00:15.00]three"))
        #expect(lyrics.index(at: 2) == nil)
        #expect(lyrics.index(at: 10) == 1)
        #expect(lyrics.index(at: 99) == 2)
    }
}

@Suite struct T3FailureTests {
    @Test func aModeRefusalSaysWhatToDo() {
        let raw =
            #"{"_tag":"OrchestratorMcpFailure","code":"runtime_mode_escalation_denied","message":"Thread x now runs in full-access/default mode"}"#
        #expect(T3MCP.readable(failure: raw).contains("Full access"))
        #expect(T3MCP.readable(failure: "boom") == "boom")
    }
}

@Suite struct UpdateTests {
    @Test func comparesVersionsNumerically() {
        #expect(Update.isNewer("v1.10.0", than: "1.9.3"))
        #expect(Update.isNewer("1.1.1", than: "1.1"))
        #expect(!Update.isNewer("1.1.0", than: "1.1.0"))
        #expect(!Update.isNewer("v1.0.9", than: "1.1.0"))
    }

    @Test func picksTheZipOfAPublishedRelease() {
        let json = """
            {"tag_name":"v1.2.0","draft":false,"prerelease":false,"assets":[
              {"name":"Gamut-1.2.0.dmg","browser_download_url":"https://example.com/a.dmg"},
              {"name":"Gamut-1.2.0.zip","browser_download_url":"https://example.com/a.zip"}]}
            """
        let release = Update.release(fromLatest: Data(json.utf8))
        #expect(
            release
                == .init(
                    version: "1.2.0", download: URL(string: "https://example.com/a.zip")!,
                    notes: ""))
        #expect(
            Update.release(fromLatest: Data(#"{"tag_name":"v1","draft":true,"assets":[]}"#.utf8))
                == nil)
        #expect(Update.release(fromLatest: Data("nope".utf8)) == nil)
    }
}

@Suite struct TabHeightTests {
    @Test func tabsGrowWithTheirContentUpToTheMaximum() {
        #expect(AgentsLayout.usageHeight(windowCounts: []) == 150)
        #expect(
            AgentsLayout.usageHeight(windowCounts: [2])
                < AgentsLayout.usageHeight(windowCounts: [2, 2]))
        #expect(
            AgentsLayout.usageHeight(windowCounts: Array(repeating: 2, count: 9))
                == AgentsLayout.maxHeight)
        #expect(AgentsLayout.clipboardHeight(items: 0) < AgentsLayout.clipboardHeight(items: 6))
        #expect(AgentsLayout.clipboardHeight(items: 6) == AgentsLayout.clipboardHeight(items: 30))
        #expect(AgentsLayout.filesHeight(staged: 3) < AgentsLayout.filesHeight(staged: 11))
    }
}

@Suite struct BatteryTests {
    @Test func detailReadsTheStateAndTheTimeLeft() {
        #expect(BatteryState(level: 0.5, charging: true, minutes: 72).detail == "1h 12m to full")
        #expect(BatteryState(level: 0.5, charging: false, minutes: 40).detail == "40m left")
        #expect(BatteryState(level: 0.5, charging: true).detail == "Charging")
        #expect(BatteryState(level: 0.5, charging: false).detail == "On battery")
    }
}

@Suite struct MusicCatalogTests {
    @Test func searchAndRecentsBecomeItems() {
        let json = """
            {"data":{"results":{"albums":{"data":[{"id":"1","type":"albums","attributes":{
            "name":"Unfazed. - Single","artistName":"Season 25",
            "artwork":{"url":"https://x/{w}x{h}bb.jpg"}}}]},
            "songs":{"data":[{"id":"2","type":"songs","attributes":{"name":"Get Lucky","artistName":"Daft Punk"}}]}}}}
            """
        let items = MusicCatalog.parse(amapi: Data(json.utf8))
        #expect(items.map(\.kind) == [.song, .single])
        #expect(items[0].apiType == "songs")
        #expect(items[1].title == "Unfazed.")
        #expect(items[1].artworkURL?.absoluteString == "https://x/240x240bb.jpg")
    }

    @Test func apiErrorsAreReadable() {
        let json =
            #"{"data":{"errors":[{"title":"Invalid Parameter Value","detail":"limit too big"}]}}"#
        #expect(MusicCatalog.parse(amapi: Data(json.utf8)).isEmpty)
        #expect(MusicCatalog.errorDetail(amapi: Data(json.utf8)) == "limit too big")
        #expect(MusicCatalog.recentlyPlayedPath.hasSuffix("limit=20"))
    }

    @Test func ciderQueueKeepsItsOrder() {
        let json = """
            [{"id":"9","type":"songs","attributes":{"name":"Within","artistName":"Daft Punk"}},
            {"id":"8","type":"songs","attributes":{"name":"Beyond","artistName":"Daft Punk"}}]
            """
        #expect(MusicCatalog.parse(queue: Data(json.utf8)).map(\.title) == ["Within", "Beyond"])
        #expect(MusicCatalog.parse(queue: Data(#"{"error":"x"}"#.utf8)).isEmpty)
    }

    @Test func seekAndJumpPostJSON() throws {
        let seek = try #require(CiderPlayback.seekRequest(seconds: 61.5, token: "t"))
        #expect(seek.url?.path.hasSuffix("/playback/seek") == true)
        #expect(String(decoding: seek.httpBody ?? Data(), as: UTF8.self) == #"{"position":61.5}"#)
        let jump = try #require(CiderPlayback.jumpRequest(index: 3, token: "t"))
        #expect(jump.url?.path.hasSuffix("/queue/change-to-index") == true)
        #expect(String(decoding: jump.httpBody ?? Data(), as: UTF8.self) == #"{"index":3}"#)
    }

    @Test func spotifyLinksBecomeURIs() {
        #expect(
            MusicCatalog.spotifyURI(
                from: "https://open.spotify.com/intl-pt/album/4aawyAB9vmqN3uQ7FjRGTy?si=x")
                == "spotify:album:4aawyAB9vmqN3uQ7FjRGTy")
        #expect(MusicCatalog.spotifyURI(from: "spotify:track:abc") == "spotify:track:abc")
        #expect(MusicCatalog.spotifyURI(from: "daft punk") == nil)
    }

    @Test func scriptRowsAndQuoting() {
        let rows = MusicCatalog.parse(
            rows: "song\tABC\tOne More Time\tDaft Punk\nplaylist\tMix\tMix\t")
        #expect(rows.map(\.title) == ["One More Time", "Mix"])
        #expect(MusicCatalog.quote("a\"b\\c") == "\"a\\\"b\\\\c\"")
    }
}

@Suite struct AppleLyricsTests {
    private let wordTTML = """
        <tt><body><div>\
        <p begin="1:02.500" end="1:05.000"><span begin="1:02.500" end="1:03.000">Like</span> \
        <span begin="1:03.000" end="1:03.500">the</span> <span begin="1:03.500" end="1:04.000">Phoe</span>\
        <span begin="1:04.000" end="1:05.000">nix</span>\
        <span ttm:role="x-bg"><span begin="1:04.000" end="1:05.000">(oh)</span></span></p>\
        <p begin="70.5s" end="72s">Plain line</p></div></body></tt>
        """

    @Test func wordsKeepTheirTimingAndSpacing() throws {
        let lyrics = try #require(TTML.lyrics(from: wordTTML))
        #expect(lyrics.lines.map(\.time) == [62.5, 70.5])
        #expect(lyrics.lines[0].text == "Like the Phoenix")
        let words = lyrics.lines[0].words
        #expect(words.map(\.text) == ["Like", "the", "Phoe", "nix"])
        #expect(words.map(\.spaceAfter) == [true, true, false, false])
        #expect(lyrics.lines[1].words.isEmpty)
        #expect(lyrics.hasWords)
        #expect(words[0].progress(at: 62.75) == 0.5)
    }

    @Test func clockFormats() {
        #expect(TTML.clock("1:02.706") == 62.706)
        #expect(TTML.clock("6.728s") == 6.728)
        #expect(TTML.clock("1:00:01") == 3601)
        #expect(TTML.clock("x") == nil)
    }

    @Test func amapiReplyCarriesTheTTML() throws {
        let reply = try JSONSerialization.data(withJSONObject: [
            "data": ["data": [["attributes": ["ttml": wordTTML]]]]
        ])
        #expect(AppleLyrics.lyrics(amapi: reply)?.lines.count == 2)
        #expect(AppleLyrics.lyrics(amapi: Data(#"{"data":{"errors":[]}}"#.utf8)) == nil)
    }
}

@Suite struct KaraokeMotionTests {
    @Test func liftRisesOnceAndSettles() {
        #expect(KaraokeMotion.lift(since: -1) == 0)
        let samples = stride(from: 0.1, through: 1.4, by: 0.1).map(KaraokeMotion.lift(since:))
        #expect(samples == samples.sorted())
        #expect(samples.allSatisfy { $0 <= 1 })
        #expect(KaraokeMotion.lift(since: 2) == 1)
    }

    @Test func onlyShortLongWordsSwell() {
        #expect(KaraokeMotion.isEmphasised(text: "love", duration: 1.5))
        #expect(!KaraokeMotion.isEmphasised(text: "love", duration: 0.5))
        #expect(!KaraokeMotion.isEmphasised(text: "unbelievable", duration: 2))
        #expect(!KaraokeMotion.isEmphasised(text: "I", duration: 2))
    }

    @Test func lettersSwellOneAfterAnother() {
        let first = KaraokeMotion.emphasis(duration: 2, glyph: 0, of: 4, elapsed: 0.5)
        let last = KaraokeMotion.emphasis(duration: 2, glyph: 3, of: 4, elapsed: 0.5)
        #expect(first.scale > 1 && last == .none)
        #expect(KaraokeMotion.emphasis(duration: 2, glyph: 3, of: 4, elapsed: 2.1) == .none)
    }
}

@Suite struct MotionCoverTests {
    @Test func albumAndVideoAreFoundInTheReplies() {
        let song = #"{"data":{"data":[{"relationships":{"albums":{"data":[{"id":"42"}]}}}]}}"#
        #expect(MusicCatalog.parse(albumID: Data(song.utf8)) == "42")
        let album = """
            {"data":{"data":[{"attributes":{"editorialVideo":{"motionSquareVideo1x1":
            {"video":"https://x/y.m3u8"}}}}]}}
            """
        #expect(
            MusicCatalog.parse(motionCover: Data(album.utf8))?.absoluteString == "https://x/y.m3u8")
        let still = #"{"data":{"data":[{"attributes":{"name":"RAM"}}]}}"#
        #expect(MusicCatalog.parse(motionCover: Data(still.utf8)) == nil)
    }
}

@Suite struct AppleNotesTests {
    @Test func rowsBecomeNotesNewestFirst() {
        let notes = AppleNotes.parse(rows: "a\tOld\tNotes\t100\nb\tNew\tWork\t200,5\nbroken\n")
        #expect(notes.map(\.id) == ["b", "a"])
        #expect(notes[0].folder == "Work")
        #expect(notes[0].modified.timeIntervalSince1970 == 200.5)
    }

    @MainActor @Test func richTextRoundTrips() {
        let html =
            "<div><h1>Plan</h1></div><div>Ship <b>this</b> &amp; <i>that</i></div>"
            + "<ul><li>one</li><li>two</li></ul><div><br></div><div><u>under</u></div>"
        let text = AppleNotes.attributed(html: html)
        #expect(AppleNotes.name(of: text) == "Plan")
        let back = AppleNotes.html(from: text)
        #expect(back.contains("font-size: 24px\">Plan</span>"))
        #expect(back.contains("<b>this</b>"))
        #expect(back.contains("&amp;"))
        #expect(back.contains("<i>that</i>"))
        #expect(back.contains("<ul><li>one</li><li>two</li></ul>"))
        #expect(back.contains("<u>under</u>"))
    }

    @MainActor @Test func renameReplacesTheFirstLineOnly() {
        let text = AppleNotes.attributed(html: "<div><h1>Old</h1></div><div>Body</div>")
        let renamed = AppleNotes.renamed(text, to: "New")
        #expect(renamed.string.hasPrefix("New\n"))
        #expect(renamed.string.hasSuffix("Body"))
        #expect(
            AppleNotes.html(from: renamed).hasPrefix(
                "<div><b><span style=\"font-size: 24px\">New</span></b></div>"))
    }

    @Test func picturesAndTablesStayReadOnly() {
        #expect(AppleNotes.canEdit(html: "<div>hi</div>"))
        #expect(!AppleNotes.canEdit(html: "<div><img src=\"x\"></div>"))
        #expect(!AppleNotes.canEdit(html: "<table><tr><td>1</td></tr></table>"))
    }
}

@Suite struct HomeLayoutTests {
    @Test func cardsFillTheGridColumnByColumn() {
        let placed = HomeLayout.place(HomeLayout.standard).map {
            [$0.tile.widget.rawValue, "\($0.column)\($0.row)"]
        }
        #expect(
            placed == [
                ["weather", "00"], ["calendar", "10"], ["timer", "11"], ["system", "20"],
            ])
    }

    @Test func resizingKeepsEveryCardOnThePage() {
        let tiles = HomeLayout.standard
        // The calendar can take the room the timer leaves only if the timer goes elsewhere.
        #expect(HomeLayout.resizing(.calendar, columns: 2, rows: 1, in: tiles) == tiles)
        let wide = HomeLayout.resizing(
            .timer, columns: 1, rows: 1, in: [HomeTile(.timer, tall: false)])
        #expect(wide.first?.columns == 1)
        let alone = HomeLayout.resizing(
            .timer, columns: 3, rows: 2, in: [HomeTile(.timer, tall: false)])
        #expect(alone.first.map { [$0.columns, $0.rows] } == [3, 2])
    }

    @Test func addingFallsBackToASmallCardAndStopsWhenFull() {
        let full = HomeLayout.standard
        #expect(HomeLayout.adding(.clock, to: full) == full)
        let room = [HomeTile(.weather, tall: true)]
        let added = HomeLayout.adding(.system, to: room)
        #expect(added.last.map { [$0.columns, $0.rows] } == [1, 2])
        let tight = [
            HomeTile(.weather, tall: true), HomeTile(.calendar, tall: true),
            HomeTile(.timer, columns: 1, rows: 1),
        ]
        #expect(
            HomeLayout.adding(.system, to: tight).last.map { [$0.columns, $0.rows] } == [1, 1])
    }

    @Test func savedLayoutsFromTheTallAndShortDaysStillLoad() throws {
        let old = Data(
            #"{"homeLayout":[{"widget":"weather","tall":true},{"widget":"timer","tall":false}]}"#
                .utf8)
        let settings = try JSONDecoder().decode(GamutSettings.self, from: old)
        #expect(
            settings.homeLayout == [
                HomeTile(.weather, columns: 1, rows: 2), HomeTile(.timer, columns: 1, rows: 1),
            ])
    }

    @Test func draggingLandsWhereTheTargetWas() {
        let order = { (tiles: [HomeTile]) in tiles.map(\.widget) }
        let tiles = HomeLayout.standard
        #expect(
            order(HomeLayout.moving(.weather, to: .timer, in: tiles))
                == [.calendar, .timer, .weather, .system])
        #expect(
            order(HomeLayout.moving(.system, to: .weather, in: tiles))
                == [.system, .weather, .calendar, .timer])
    }

    @Test func oldSettingsGetTheStandardLayout() throws {
        let settings = try JSONDecoder().decode(GamutSettings.self, from: Data("{}".utf8))
        #expect(settings.homeLayout == HomeLayout.standard)
        #expect(!settings.calendarShowsToday)
    }

    @Test func monthGridStartsOnTheFirstWeekday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        let december = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 10)))
        let weeks = MonthGrid.weeks(of: december, calendar: calendar)
        #expect(weeks.count == 5)
        #expect(weeks[0] == [nil, 1, 2, 3, 4, 5, 6])
        #expect(weeks[4] == [28, 29, 30, 31, nil, nil, nil])
        #expect(MonthGrid.weekdaySymbols(calendar: calendar).first == "M")
    }
}

@Suite struct InterludeTests {
    @Test func breaksOfFourSecondsOrMoreGetAnInterlude() {
        let word = { (time: Double, end: Double, text: String) in
            Lyrics.Word(time: time, end: end, text: text)
        }
        let lyrics = Lyrics(lines: [
            Lyrics.Line(time: 10, text: "One", words: [word(10, 11, "One")]),
            Lyrics.Line(time: 12, text: "Two", words: [word(12, 13, "Two")]),
            Lyrics.Line(time: 20, text: "Three", words: [word(20, 21, "Three")]),
        ]).withInterludes()
        #expect(lyrics.lines.map(\.text) == ["", "One", "Two", "", "Three"])
        #expect(lyrics.lines[3].time == 13)
        #expect(lyrics.interludeProgress(3, at: 16.5) == 0.5)
        #expect(lyrics.interludeProgress(0, at: 0) == 0)
    }

    @Test func lineTimedLyricsKeepTheirOwnBreaks() throws {
        let lyrics = try #require(Lyrics(lrc: "[00:01.00] Hi\n[00:05.00]\n[00:09.00] Bye"))
        #expect(lyrics.withInterludes().lines.map(\.text) == ["Hi", "", "Bye"])
    }
}

@Suite struct SmoothClockTests {
    @Test func easesTowardLateReportsAndJumpsOnSeeks() {
        let clock = SmoothClock()
        let start = Date(timeIntervalSince1970: 0)
        #expect(clock.position(10, at: start, playing: true) == 10)
        // The player reports 0.1 s behind: the clock keeps moving forward, only slower.
        let next = clock.position(10.0, at: start + 1 / 60, playing: true)
        #expect(next > 10 && next < 10 + 1 / 60)
        // A seek lands at once.
        #expect(clock.position(42, at: start + 2 / 60, playing: true) == 42)
        // Paused: exactly what the player says.
        #expect(clock.position(42.5, at: start + 3 / 60, playing: false) == 42.5)
    }
}

@Suite struct IslandDisplaysTests {
    @Test func followsThePointerOnlyOntoAllowedDisplays() {
        let screens = [true, false, false]  // the MacBook and two external displays
        let macbook = IslandDisplays()
        #expect(macbook.screen(isBuiltIn: screens, pointer: 2, current: 0) == 0)
        let external = IslandDisplays(builtIn: false, external: true)
        #expect(external.screen(isBuiltIn: screens, pointer: 0, current: nil) == 1)
        #expect(external.screen(isBuiltIn: screens, pointer: 0, current: 2) == 2)
        let all = IslandDisplays(builtIn: true, external: true)
        #expect(all.screen(isBuiltIn: screens, pointer: 2, current: 0) == 2)
        // Lid closed, MacBook only: the island still shows on an external display.
        #expect(macbook.screen(isBuiltIn: [false], pointer: 0, current: nil) == 0)
    }

    @Test func everyAllowedDisplayGetsAnIsland() {
        let screens = [true, false, false]
        #expect(IslandDisplays().allowed(isBuiltIn: screens) == [0])
        #expect(
            IslandDisplays(builtIn: false, external: true).allowed(isBuiltIn: screens) == [1, 2])
        #expect(
            IslandDisplays(builtIn: true, external: true).allowed(isBuiltIn: screens) == [0, 1, 2])
        // Nothing allowed connected: every screen gets one.
        #expect(IslandDisplays().allowed(isBuiltIn: [false, false]) == [0, 1])
        #expect(IslandDisplays().allowed(isBuiltIn: []).isEmpty)
    }

    @Test func openStatesStayOnTheActiveDisplay() {
        #expect(NotchMode.agents.shown(onActiveDisplay: true, resting: .compact) == .agents)
        #expect(NotchMode.agents.shown(onActiveDisplay: false, resting: .compact) == .compact)
        #expect(NotchMode.expanded.shown(onActiveDisplay: false, resting: .hidden) == .hidden)
        #expect(
            NotchMode.permission.shown(onActiveDisplay: false, resting: .attention) == .attention)
        #expect(NotchMode.compact.shown(onActiveDisplay: false, resting: .hidden) == .compact)
        #expect(NotchMode.dictating.shown(onActiveDisplay: false, resting: .hidden) == .dictating)
    }
}
