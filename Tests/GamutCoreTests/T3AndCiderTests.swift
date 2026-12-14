import Foundation
import Testing

@testable import GamutCore

@Suite struct T3ThreadTests {
    private let now = ISO8601DateFormatter().date(from: "2026-12-08T15:00:00Z")!

    private func decode(_ json: String) throws -> [T3Thread] {
        try T3Threads.decode(Data(json.utf8))
    }

    @Test func decodesAnArrayAndAWrappedList() throws {
        let item =
            #"{"threadId":"a","title":"Fix","status":"running","link":"https://app.t3.codes/threads/a","updatedAt":"2026-12-08T14:59:00.123Z","extra":1}"#
        #expect(try decode("[\(item)]").count == 1)
        #expect(try decode(#"{"threads":[\#(item)]}"#).count == 1)
        #expect(throws: (any Error).self) { try decode("nope") }
    }

    private func thread(_ status: String, pending: Int? = nil) -> T3Thread {
        T3Thread(
            threadId: "t", title: "T", status: status, link: nil, updatedAt: nil, settled: nil,
            pendingRequestCount: pending, providerInstanceId: nil, model: nil)
    }

    @Test func mapsStatusesToActivity() {
        #expect(T3Threads.activity(for: thread("running")) == .thinking)
        #expect(T3Threads.activity(for: thread("queued")) == .thinking)
        for status in ["idle", "completed", "failed", "cancelled", "interrupted", "rolled_back"] {
            #expect(T3Threads.activity(for: thread(status)) == .idle)
        }
    }

    @Test func pendingRequestsMeanWaitingOnTheUser() {
        #expect(T3Threads.activity(for: thread("running", pending: 2)) == .waitingForUser)
        #expect(T3Threads.activity(for: thread("running", pending: 0)) == .thinking)
        // Whatever a finished run left behind, nothing is waiting.
        #expect(T3Threads.activity(for: thread("completed", pending: 1)) == .idle)
        #expect(T3Threads.mayBeWaiting(thread("running")))
        #expect(!T3Threads.mayBeWaiting(thread("idle")))
    }

    @Test func readsPendingRequestsFromShow() {
        let show = Data(
            #"{"thread":{"threadId":"a","title":"x","status":"running","pendingRequestCount":3,"itemCount":9},"messages":[],"error":null}"#
                .utf8)
        #expect(T3Threads.pendingRequests(fromShow: show) == 3)
        #expect(T3Threads.pendingRequests(fromShow: Data("{}".utf8)) == nil)
    }

    @Test func readsTheModelAThreadRunsOn() {
        let show = Data(
            #"{"thread":{"threadId":"t","providerInstanceId":"claudeAgent","model":"claude-sonnet-5-5"}}"#
                .utf8)
        let selection = T3Threads.modelSelection(fromShow: show)

        #expect(selection?.provider == "claudeAgent")
        #expect(selection?.model == "claude-sonnet-5-5")
        #expect(T3Threads.modelSelection(fromShow: Data(#"{"thread":{}}"#.utf8)) == nil)
    }

    @Test func listsEveryUnsettledThread() throws {
        let threads = try decode(
            """
            [{"threadId":"w","title":"Working","status":"running","updatedAt":"2026-12-08T10:00:00Z"},
             {"threadId":"r","title":"Recent","status":"idle","updatedAt":"2026-12-08T14:30:00Z","link":"https://app.t3.codes/threads/r"},
             {"threadId":"o","title":"Old","status":"completed","updatedAt":"2026-12-08T09:00:00Z"}]
            """)
        let sessions = T3Threads.sessions(
            threads, cwd: "/p/app", project: "App", environment: "Mac", now: now)
        // T3 Code settles threads; Gamut doesn't guess "done" from how old they are.
        #expect(sessions.map(\.id) == ["t3:w", "t3:r", "t3:o"])
        #expect(sessions[0].project == "App" && sessions[0].environment == "Mac")
        #expect(sessions.allSatisfy { $0.provider == .t3 && $0.kind == .code })
        #expect(sessions[1].projectName == "Recent")
        #expect(sessions[1].link?.absoluteString == "https://app.t3.codes/threads/r")
        #expect(sessions[0].link == nil)
    }

    @Test func sessionsCarryTheirModelAndAccount() throws {
        let threads = try decode(
            #"[{"threadId":"a","title":"A","status":"running","providerInstanceId":"claude_work","model":"claude-sonnet-5-5"}]"#
        )
        let session = try #require(T3Threads.sessions(threads, cwd: nil, now: now).first)

        #expect(session.model == "Sonnet 5.5")
        #expect(session.providerInstance == "claude_work")
    }

    @Test func countsSettledThreads() throws {
        let threads = try decode(
            """
            [{"threadId":"a","title":"A","status":"completed","settled":true},
             {"threadId":"b","title":"B","status":"completed","settled":true},
             {"threadId":"c","title":"C","status":"running","settled":true},
             {"threadId":"d","title":"D","status":"idle","settled":false}]
            """)
        #expect(T3Threads.settledCount(threads) == 2)
    }

    @Test func settledThreadsLeaveTheList() throws {
        let threads = try decode(
            """
            [{"threadId":"s","title":"Settled","status":"idle","settled":true,"updatedAt":"2026-12-08T14:59:00Z"},
             {"threadId":"o","title":"Open","status":"idle","settled":false,"updatedAt":"2026-12-08T14:59:00Z"},
             {"threadId":"w","title":"Working","status":"running","settled":true}]
            """)
        let sessions = T3Threads.sessions(threads, cwd: nil, now: now)
        // A thread that still works stays listed whatever T3 says about it.
        #expect(sessions.map(\.id) == ["t3:o", "t3:w"])
    }

    @Test func readsMessagesFromShow() {
        let show = Data(
            #"""
            {"thread":{"threadId":"a","title":"x","status":"idle"},
             "messages":[{"role":"user","runId":"r","text":"hi"},
                         {"role":"assistant","runId":"r","text":"hello"},
                         {"role":"system","text":"ignored"},
                         {"role":"assistant","text":""}],"error":null}
            """#.utf8)
        let messages = T3Threads.messages(fromShow: show)
        #expect(messages.map(\.role) == [.user, .assistant])
        #expect(messages.map(\.text) == ["hi", "hello"])
        #expect(Set(messages.map(\.id)).count == 2)
        #expect(T3Threads.messages(fromShow: Data("nope".utf8)).isEmpty)
    }

    @Test func repliesToBusyT3ThreadsButNotToOtherAgents() throws {
        let threads = try decode(#"[{"threadId":"a","title":"x","status":"running"}]"#)
        let session = try #require(
            T3Threads.sessions(threads, cwd: nil, now: now).first)
        #expect(session.activity.isWorking)
        #expect(AgentReply.canReply(to: session))
        #expect(T3Threads.threadID(of: session) == "a")
        let claude = AgentSession(
            id: "a", cwd: nil, provider: .claude, activity: .thinking, startedAt: now,
            updatedAt: now)
        #expect(T3Threads.threadID(of: claude) == nil)
        #expect(!AgentReply.canReply(to: claude))
    }

    @Test func hooksSkipT3() {
        #expect(!AgentProvider.hooked.contains(.t3))
        #expect(AgentProvider.hooked.contains(.claude))
    }
}

@Suite struct CiderPlaybackTests {
    private let info = Data(
        #"""
        {"status":"ok","info":{"name":"Shotta's.","artistName":"Season 25","albumName":"Shotta's. - Single",
        "durationInMillis":142613,"currentPlaybackTime":85.03,"remainingTime":57.58,
        "artwork":{"width":600,"height":600,"url":"https://is1-ssl.mzstatic.com/a/600x600bb.png"},
        "playParams":{"id":"1719861213","kind":"song"}}}
        """#.utf8)

    @Test func parsesNowPlaying() throws {
        let track = try #require(
            CiderPlayback.parse(nowPlaying: info, isPlaying: true, sampledAt: .now))
        #expect(track.title == "Shotta's." && track.artist == "Season 25")
        #expect(track.duration == 142.613 && abs(track.elapsed - 85.53) < 0.001)
        #expect(track.isPlaying && track.canSkipTracks)
        #expect(track.bundleID == CiderPlayback.bundleID && track.trackURI == "1719861213")
        #expect(track.artworkURL?.host == "is1-ssl.mzstatic.com")
    }

    @Test func nothingPlayingIsNil() {
        #expect(CiderPlayback.parse(nowPlaying: Data(), isPlaying: false, sampledAt: .now) == nil)
        #expect(
            CiderPlayback.parse(
                nowPlaying: Data(#"{"status":"ok"}"#.utf8), isPlaying: false, sampledAt: .now)
                == nil)
    }

    @Test func rejectsNonHTTPSArtwork() throws {
        let http = Data(#"{"info":{"name":"x","artwork":{"url":"file:///etc/passwd"}}}"#.utf8)
        let track = try #require(
            CiderPlayback.parse(nowPlaying: http, isPlaying: false, sampledAt: .now))
        #expect(track.artworkURL == nil)
    }

    @Test func readsIsPlaying() {
        #expect(CiderPlayback.parse(isPlaying: Data(#"{"status":"ok","is_playing":true}"#.utf8)))
        #expect(!CiderPlayback.parse(isPlaying: Data("{}".utf8)))
    }

    @Test func requestCarriesTokenInAppTokenHeader() throws {
        let request = try #require(CiderPlayback.request("next", token: "tok", post: true))
        #expect(request.url?.absoluteString == "http://localhost:10767/api/v1/playback/next")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "apptoken") == "tok")
        #expect(CiderPlayback.request("next", token: "") == nil)
    }
}

@Suite struct MarkdownTests {
    @Test func parsesTheBlocksChatMessagesUse() {
        let text = """
            ## Plan
            Intro line
            second line

            - one
              - nested
            1. first
            > quoted
            ---
            ```swift
            let x = 1
            ```
            | a | b |
            """
        #expect(
            Markdown.blocks(text) == [
                .heading(level: 2, text: "Plan"),
                .paragraph("Intro line\nsecond line"),
                .bullet(indent: 0, text: "one"),
                .bullet(indent: 1, text: "nested"),
                .numbered(1, indent: 0, text: "first"),
                .quote("quoted"),
                .rule,
                .code("let x = 1"),
                .code("| a | b |"),
            ])
    }

    @Test func anUnterminatedFenceShowsWhatHasArrived() {
        #expect(Markdown.blocks("```\nlet x") == [.code("let x")])
    }

    @Test func aHashWithoutASpaceIsNotAHeading() {
        #expect(Markdown.blocks("#hashtag") == [.paragraph("#hashtag")])
    }

    @Test func rendersCommonHTMLAndLeavesTheRest() {
        func plain(_ text: String) -> String { String(Markdown.attributed(text).characters) }
        #expect(plain("<b>hi</b><br>there") == "hi\nthere")
        #expect(plain("<ul><li>a</li><li>b</li></ul>").contains("- a"))
        // Unknown tags stay as the text they are, and code spans are never rewritten.
        #expect(plain("a <custom> b") == "a <custom> b")
        #expect(plain("use `Array<Int>` here") == "use Array<Int> here")
    }

    @Test func onlyWebLinksStayClickable() {
        func links(_ text: String) -> [URL] { Markdown.attributed(text).runs.compactMap(\.link) }
        #expect(links("[ok](https://example.com)").count == 1)
        #expect(links("<a href=\"https://example.com\">ok</a>").count == 1)
        #expect(links("[bad](javascript:alert(1))").isEmpty)
        #expect(links("[bad](file:///etc/passwd)").isEmpty)
    }

    @Test func messageIdsDoNotDependOnTheText() {
        func show(_ texts: [String]) -> Data {
            let items = texts.map { #"{"role":"assistant","runId":"r1","text":"\#($0)"}"# }
            return Data(#"{"messages":[\#(items.joined(separator: ","))]}"#.utf8)
        }
        // A reply that streams keeps its id while its text grows: the scroll must not move.
        let short = T3Threads.messages(fromShow: show(["Working"]))
        let long = T3Threads.messages(fromShow: show(["Working on it, almost there"]))
        #expect(short.first?.id == long.first?.id)
        // A new message adds one id and leaves the others alone.
        let before = T3Threads.messages(fromShow: show(["a", "b"]))
        let after = T3Threads.messages(fromShow: show(["a", "b", "c"]))
        #expect(Set(after.map(\.id)).isSuperset(of: before.map(\.id)))
        #expect(after.count == 3 && Set(after.map(\.id)).count == 3)
        // Messages of different runs never share an id.
        let runs = Data(
            #"{"messages":[{"role":"user","runId":"r1","text":"x"},{"role":"user","runId":"r2","text":"x"}]}"#
                .utf8)
        #expect(Set(T3Threads.messages(fromShow: runs).map(\.id)).count == 2)
    }
}

@Suite struct T3TimelineTests {
    @Test func readsMessagesAndToolCalls() throws {
        let user = #"{"id":"u","type":"user_message","text":"Hi"}"#
        #expect(T3Timeline.message(fromItem: user)?.role == .user)
        let command =
            #"{"id":"c","type":"command_execution","input":"ls -la\nmore","output":"total 0"}"#
        let tool = try #require(T3Timeline.message(fromItem: command))
        #expect(tool.role == .tool && tool.tool == "Bash" && tool.text == "ls -la")
        #expect(tool.detail == "total 0")
        #expect(T3Timeline.message(fromItem: #"{"id":"r","type":"reasoning","text":"hm"}"#) == nil)
        #expect(T3Timeline.message(fromItem: "garbage") == nil)
    }

    @Test func readsASubagent() throws {
        let node = """
            {"id":"n","title":"Fetch docs","model":"claude-haiku-5-5","status":"completed",
            "result":"done","modelSelection":{"instanceId":"claudeAgent","model":"claude-haiku-5-5",
            "options":[{"id":"effort","value":"medium"}]}}
            """
        let agent = try #require(T3Timeline.subagent(fromNode: node))
        #expect(agent.model == "Haiku 5.5" && agent.effort == "medium")
        #expect(!agent.isRunning && agent.result == "done")
    }
}

@Suite struct QuoteReplyTests {
    @Test func quotesThenNoteThenReply() {
        let text = AgentReply.withQuote("line one\nline two", note: "why?", reply: "please fix")
        #expect(text == "> line one\n> line two\n\nwhy?\n\nplease fix")
    }

    @Test func aQuoteAloneIsEnoughButNothingIsNot() {
        #expect(AgentReply.withQuote("x", note: "", reply: "  ") == "> x")
        #expect(AgentReply.withQuote(nil, note: "", reply: " ") == nil)
    }
}

@Suite struct T3MCPTests {
    @Test func pkceMatchesTheRFCExample() {
        let challenge = T3MCP.codeChallenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        #expect(challenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
        #expect(T3MCP.codeVerifier().count >= 43)
    }

    @Test func redirectNeedsTheRightState() throws {
        let url = try #require(URL(string: "http://127.0.0.1:53682/callback?code=abc&state=s1"))
        #expect(T3MCP.authorizationCode(fromRedirect: url, state: "s1") == "abc")
        #expect(T3MCP.authorizationCode(fromRedirect: url, state: "other") == nil)
    }

    @Test func authorizeURLCarriesPKCEAndResource() throws {
        let base = try #require(URL(string: "http://127.0.0.1:3773"))
        let url = try #require(
            T3MCP.authorizeURL(
                base: base, clientID: "c", redirect: "http://127.0.0.1:1/callback", challenge: "ch",
                state: "s"))
        let text = url.absoluteString
        #expect(text.contains("/oauth/mcp/authorize?"))
        #expect(text.contains("code_challenge_method=S256") && text.contains("resource="))
    }

    @Test func readsTokenResponses() {
        let now = Date(timeIntervalSince1970: 100)
        let body = Data(#"{"access_token":"t","expires_in":60}"#.utf8)
        let parsed = T3MCP.token(fromResponse: body, now: now)
        #expect(parsed?.token == "t" && parsed?.expires == now.addingTimeInterval(60))
        #expect(T3MCP.token(fromResponse: Data("{}".utf8), now: now) == nil)
    }

    @Test func readsJSONAndEventStreamResults() {
        let json = #"{"jsonrpc":"2.0","id":2,"result":{"content":[{"type":"text","text":"ok"}]}}"#
        #expect(T3MCP.result(fromResponse: Data(json.utf8)) == .text("ok"))
        let sse = "event: message\ndata: \(json)\n\n"
        #expect(T3MCP.result(fromResponse: Data(sse.utf8)) == .text("ok"))
        let failed = #"{"result":{"isError":true,"content":[{"type":"text","text":"no"}]}}"#
        #expect(T3MCP.result(fromResponse: Data(failed.utf8)) == .failure("no"))
        let error = #"{"error":{"code":-1,"message":"bad"}}"#
        #expect(T3MCP.result(fromResponse: Data(error.utf8)) == .failure("bad"))
    }
}

@Suite struct T3ModelsTests {
    @Test func listsEnabledProvidersWithModelsAndEfforts() {
        let text = """
            {"providers":[
            {"providerInstanceId":"codex","driverKind":"codex","displayName":"Codex","models":[],
             "constraints":["Provider instance is disabled."]},
            {"providerInstanceId":"claudeAgent","driverKind":"claudeAgent","displayName":"Claude",
             "models":[{"id":"claude-sonnet-5-5","label":"Claude Sonnet 5.5","options":[
             {"id":"effort","values":["low","high"],"default":"high"},{"id":"ultracode","values":[false,true]}]}],"constraints":[]}]}
            """
        let providers = T3Models.providers(fromCapabilities: text)
        #expect(providers.count == 1)
        #expect(providers[0].models[0].efforts == ["low", "high"])
        #expect(providers[0].models[0].defaultEffort == "high")
        #expect(providers[0].models[0].hasUltracode)
    }

    @Test func readsAThreadsSelectionAndAnUploadSlot() throws {
        let configure =
            #"{"modelSelection":{"instanceId":"claudeAgent","model":"m","options":{"effort":"max"}}}"#
        let selection = try #require(T3Models.selection(fromConfigure: configure))
        #expect(selection.provider == "claudeAgent" && selection.effort == "max")
        #expect(!selection.ultracode && selection.access == nil)
        let full =
            #"{"modelSelection":{"instanceId":"c","model":"m","options":{"ultracode":true}},"runtimeMode":"full-access"}"#
        let parsed = try #require(T3Models.selection(fromConfigure: full))
        #expect(parsed.ultracode && parsed.access == "full-access")
        let prepare = #"{"attachmentId":"a1","uploadUrl":"http://127.0.0.1:3773/u/x"}"#
        #expect(T3Models.upload(fromPrepare: prepare)?.id == "a1")
    }
}

@Suite struct SignInCodeTests {
    @Test func readsTheCredentialAndKeepsTheStandardScopes() {
        let json = Data(#"{"id":"1","credential":"abc123","scopes":["orchestration:read"]}"#.utf8)
        #expect(T3MCP.signInCode(fromPairing: json) == "abc123")
        #expect(T3MCP.signInCode(fromPairing: Data("nope".utf8)) == nil)
        // A code with narrower scopes cannot grant Full access on T3's approval page.
        #expect(!T3MCP.signInCodeArguments.contains("--scope"))
    }
}

@Suite struct DictationTests {
    @Test func buildsTheSpeechRequestAndReadsTheAnswer() {
        #expect(
            Dictation.transcribeURL(port: 6091, language: "pt").absoluteString
                == "http://127.0.0.1:6091/transcribe?language=pt")
        #expect(
            Dictation.text(fromTranscription: Data(#"{"text":" olá ","processingMs":4}"#.utf8))
                == "olá")
        #expect(Dictation.text(fromTranscription: Data("no".utf8)) == nil)
    }

    @Test func trustsACleanedAnswerOnlyWhenItStillLooksLikeTheTranscript() {
        func answer(_ text: String) -> Data {
            Data(#"{"choices":[{"message":{"content":"\#(text)"}}]}"#.utf8)
        }
        let raw = "um send me the report by friday"
        #expect(
            Dictation.cleaned(fromResponse: answer("Send me the report by Friday."), raw: raw)
                != nil)
        #expect(Dictation.cleaned(fromResponse: answer(""), raw: raw) == nil)
        #expect(
            Dictation.cleaned(fromResponse: answer(String(repeating: "x", count: 300)), raw: raw)
                == nil)
        #expect(
            Dictation.cleaned(fromResponse: answer("<transcript>Hi.</transcript>"), raw: "hi")
                == "Hi.")
        // Said twice, or cut off at the token limit: the raw transcript is typed instead.
        #expect(
            Dictation.cleaned(
                fromResponse: answer(
                    "Send me the report by Friday.\\n\\nSend me the report by Friday."),
                raw: raw) == nil)
        #expect(Dictation.cleaned(fromResponse: answer("Bye. Bye."), raw: "bye bye") == nil)
        #expect(
            Dictation.cleaned(
                fromResponse: Data(
                    #"{"choices":[{"message":{"content":"Send me"},"finish_reason":"length"}]}"#
                        .utf8), raw: raw) == nil)
    }

    @Test func showsTheNewestWords() {
        #expect(Dictation.tail(of: "short") == "short")
        #expect(Dictation.tail(of: "one two three four", limit: 10) == "…three four")
    }

    @Test func measuresLoudness() {
        #expect(Dictation.level(of: []) == 0)
        #expect(Dictation.level(of: [Float](repeating: 0.5, count: 100)) == 1)
        #expect(Dictation.level(of: [Float](repeating: 0, count: 100)) == 0)
    }
}

@Suite struct DictationModelsTests {
    @Test func appleModelNeedsNoDownloadAndItsAnswerIsChecked() {
        #expect(CleanupModel.named("apple-foundation").isApple)
        #expect(!CleanupModel.named(CleanupModel.defaultID).isApple)
        #expect(Dictation.cleaned("<transcript>Olá.</transcript>\n", raw: "olá") == "Olá.")
        #expect(Dictation.cleaned("", raw: "olá") == nil)
        #expect(Dictation.cleaned(String(repeating: "a", count: 200), raw: "olá") == nil)
    }

    @Test func labelledAnswersKeepOnlyTheCleanedText() {
        let raw = "um so we should uh ship it on friday"
        #expect(
            Dictation.cleaned(
                "Texto normal:\nso we should ship it on friday\n\nCleaned up text:\nWe should ship it on Friday.",
                raw: raw) == "We should ship it on Friday.")
        #expect(
            Dictation.cleaned(
                "**Texto limpo:** Vamos lançar na sexta.", raw: "vamos lançar na sexta")
                == "Vamos lançar na sexta.")
        // Said by the speaker, so it stays.
        #expect(
            Dictation.cleaned("Final result: we won.", raw: "final result we won")
                == "Final result: we won.")
    }

    @Test func theCatalogsHaveUniqueIDsAndADefault() {
        #expect(Set(SpeechModel.all.map(\.id)).count == SpeechModel.all.count)
        #expect(Set(CleanupModel.all.map(\.id)).count == CleanupModel.all.count)
        #expect(SpeechModel.named("nope").id == SpeechModel.defaultID)
        #expect(CleanupModel.named("nope").id == CleanupModel.defaultID)
        #expect(
            SpeechModel.all.contains { $0.isWhisper } && SpeechModel.all.contains { !$0.isWhisper })
    }

    @Test func writesAValidWAVAndWhisperBody() {
        let wav = Dictation.wav(from: [0, 1, -1])
        #expect(wav.count == 44 + 6 && String(decoding: wav.prefix(4), as: UTF8.self) == "RIFF")
        let (body, boundary) = Dictation.whisperBody(wav: wav)
        let text = String(decoding: body, as: UTF8.self)
        #expect(
            text.contains("name=\"language\"\r\n\r\nauto") && text.hasSuffix("--\(boundary)--\r\n"))
    }

    @Test func fnCountsInCombinationsExceptOnKeysThatSetItThemselves() {
        let both = DictationKey.function | DictationKey.option
        #expect(DictationKey.modifiers(of: both, keyCode: 45) == both)  // fn⌥N
        #expect(DictationKey.modifiers(of: DictationKey.function, keyCode: 123) == 0)  // ←
        #expect(DictationKey.symbols(for: both) == "fn⌥")
        #expect(Dictation.prompt(rewrite: true).contains("what they meant"))
        #expect(Dictation.prompt(rewrite: false).contains("Portuguese stays Portuguese"))
    }

    @Test func vocabularyReachesThePromptAndWhisper() {
        #expect(Dictation.terms(from: "Claude, Sonnet\n Opus ,") == ["Claude", "Sonnet", "Opus"])
        #expect(Dictation.prompt(rewrite: false, vocabulary: ["Claude"]).contains("uses: Claude."))
        let (body, _) = Dictation.whisperBody(wav: Data(), vocabulary: ["Claude", "Sonnet"])
        #expect(String(decoding: body, as: UTF8.self).contains("Claude, Sonnet"))
    }

    @Test func namesModifiersAndSizesTheIsland() {
        #expect(DictationKey.modifier(forKeyCode: 54)?.name == "Right ⌘")
        #expect(DictationKey.modifier(forKeyCode: 0) == nil)
        #expect(DictationKey.symbols(for: DictationKey.command | DictationKey.control) == "⌃⌘")
        #expect(Dictation.rows(text: "", hasStatus: false) == 0)
        #expect(Dictation.rows(text: "hi", hasStatus: false) == 1)
        #expect(Dictation.rows(text: String(repeating: "a", count: 500), hasStatus: false) == 3)
        #expect(Dictation.rows(text: "anything", hasStatus: true) == -1)
    }

    @Test func oldSettingsGetTheDefaultKeyAndModels() throws {
        let settings = try JSONDecoder().decode(GamutSettings.self, from: Data("{}".utf8))
        #expect(
            settings.dictationKey == .rightCommand && settings.speechModel == SpeechModel.defaultID)
    }
}

@Suite struct MemoryFitTests {
    private let sixteen: UInt64 = 16 << 30

    @Test func judgesModelsAgainstTheMemory() {
        #expect(MemoryFit.of(size: "509 MB", memory: sixteen) == .comfortable)
        #expect(MemoryFit.of(size: "2.7 GB", memory: sixteen) == .comfortable)
        #expect(MemoryFit.of(size: "5.4 GB", memory: sixteen) == .heavy)
        #expect(MemoryFit.of(size: "12.1 GB", memory: sixteen) == .tooBig)
        #expect(MemoryFit.of(size: "2.7 GB", memory: 8 << 30) == .heavy)
        #expect(MemoryFit.comfortable.note.isEmpty)
    }
}

@Suite struct KeyChordTests {
    @Test func chordsAreModifiersHeldTogether() {
        let chord = DictationKey.chord(DictationKey.control | DictationKey.option)
        #expect(chord.isChord && chord.modifierOnly && chord.name == "⌃⌥")
        #expect(!DictationKey.rightCommand.isChord)
    }

    @Test func aCustomPanelShortcutSurvivesSaving() throws {
        var settings = GamutSettings()
        settings.shortcut = .custom
        settings.customShortcut = .chord(DictationKey.command | DictationKey.shift)
        let copy = try JSONDecoder().decode(
            GamutSettings.self, from: JSONEncoder().encode(settings))
        #expect(copy.shortcut == .custom && copy.customShortcut == settings.customShortcut)
        #expect(
            try JSONDecoder().decode(GamutSettings.self, from: Data("{}".utf8)).customShortcut
                == nil)
    }
}

@Suite struct T3EnvironmentTests {
    private let links = Data(
        #"""
        {"environmentId":"local","links":[
         {"environmentId":"e1","label":"PT-DESCALEIRA","status":"reachable","access":"full-access"},
         {"environmentId":"e2","label":"toxicity","status":"unreachable","lastError":"timeout"},
         {"environmentId":"e3","status":"reachable"}]}
        """#.utf8)

    private let list = Data(
        #"""
        {"threads":[
         {"threadId":"t1","projectId":"p1","title":"Audit","status":"running","settled":false,
          "updatedAt":"2026-12-10T22:45:44.832Z","providerInstanceId":"claudeAgent","model":"claude-opus-5-5",
          "link":"t3-thread://v2/e1/t1","parentThreadId":null},
         {"threadId":"thread:subagent:x","projectId":"p1","title":"Child","status":"running",
          "parentThreadId":"t1","relationshipToParent":"subagent"},
         {"threadId":"t2","projectId":"p2","title":"Ask","status":"waiting","settled":false},
         {"threadId":"t3","projectId":"p2","title":"Rest","status":"completed","settled":false},
         {"threadId":"t4","projectId":"p2","title":"Done","status":"completed","settled":true}],
         "nextCursor":null,"total":5}
        """#.utf8)

    @Test func onlyReachableEnvironmentsAreRead() {
        let found = T3Environments.reachable(fromLinks: links)
        #expect(found.map(\.id) == ["e1", "e3"])
        #expect(found.map(\.label) == ["PT-DESCALEIRA", "e3"])
    }

    @Test func subagentsAreNotRows() {
        #expect(T3Environments.threads(fromList: list).map(\.threadId) == ["t1", "t2", "t3", "t4"])
    }

    @Test func threadsBecomeSessionsLabelledWithTheirEnvironment() {
        let environment = T3Environment(id: "e1", label: "PT-DESCALEIRA")
        let sessions = T3Environments.sessions(
            T3Environments.threads(fromList: list), in: environment,
            projects: ["p1": "Construct", "p2": "Hopper"], now: Date())
        let byTitle = Dictionary(uniqueKeysWithValues: sessions.map { ($0.title ?? "", $0) })
        // The settled, finished thread stays out; the others are all there.
        #expect(Set(byTitle.keys) == ["Audit", "Ask", "Rest"])
        #expect(byTitle["Audit"]?.activity == .thinking)
        #expect(byTitle["Ask"]?.activity == .waitingForUser)
        #expect(byTitle["Rest"]?.activity == .idle)
        #expect(sessions.allSatisfy { $0.environment == "PT-DESCALEIRA" && $0.cwd == nil })
        #expect(byTitle["Audit"]?.project == "Construct")
        #expect(byTitle["Audit"]?.id == "t3:t1")
    }

    @Test func waitingOnAnotherThreadIsNotWaitingOnTheUser() throws {
        let data = Data(
            #"{"threads":[{"threadId":"a","title":"A","status":"waiting","blockedOnThreadWait":true}]}"#
                .utf8)
        let thread = try #require(T3Threads.decode(data).first)
        #expect(T3Threads.activity(for: thread) == .thinking)
    }

    @Test func readsActiveAccountsOfALinkedEnvironment() {
        let capabilities = Data(
            #"""
            {"providers":[
              {"providerInstanceId":"codex","driverKind":"codex","displayName":"Codex","models":[],
               "constraints":["Provider instance is disabled."]},
              {"providerInstanceId":"claudeAgent","driverKind":"claudeAgent","displayName":"Anturio",
               "models":[{"id":"claude-sonnet-5-5"}],"constraints":[]},
              {"providerInstanceId":"claudeAgent_blint","driverKind":"claudeAgent","displayName":"BLINT",
               "models":[],"constraints":["Provider is not authenticated."]},
              {"providerInstanceId":"antigravity","driverKind":"antigravity","displayName":"Antigravity",
               "models":[],"constraints":[]}
            ]}
            """#.utf8)
        let environment = T3Environment(id: "e1", label: "PT-DESCALEIRA")
        let accounts = T3Environments.accounts(
            fromCapabilities: capabilities, environment: environment)

        #expect(accounts.map(\.id) == ["e1:claudeAgent", "e1:antigravity"])
        #expect(accounts.map(\.name) == ["Anturio", "Antigravity"])
        #expect(accounts.allSatisfy { $0.environment == "PT-DESCALEIRA" && $0.enabled })
    }
}

@Test func remoteThreadReadGivesItsMessagesOldestFirst() {
    let json = """
        {"items":[
        {"position":9,"itemId":"b","type":"assistant_message","text":"Done."},
        {"position":3,"itemId":"a","type":"user_message","text":"Fix it"},
        {"position":5,"itemId":"t","type":"tool_call","text":"ls"},
        {"position":6,"itemId":"e","type":"assistant_message","text":""}]}
        """
    let messages = T3Environments.messages(fromRead: Data(json.utf8))
    #expect(messages.map(\.id) == ["a", "b"])
    #expect(messages.map(\.role) == [.user, .assistant])
}

@Test func updateReleaseKeepsItsNotes() {
    let json = """
        {"tag_name":"v1.17.0","body":"\\n- One\\n- Two\\n","assets":[{"name":"Gamut-1.17.0.zip","browser_download_url":"https://x.test/g.zip"}]}
        """
    #expect(Update.release(fromLatest: Data(json.utf8))?.notes == "- One\n- Two")
    #expect(Update.notes(fromRelease: Data("{}".utf8)) == "")
}
