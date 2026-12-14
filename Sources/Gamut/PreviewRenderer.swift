import AppKit
import GamutCore
import SwiftUI

/// `Gamut preview <dir>`: renders every notch state with made-up sample data to PNGs, for
/// reviewing the UI and for the README. Nothing from the user's own sessions is used.
@MainActor
enum PreviewRenderer {
    /// A believable half minute of load, (cpu, gpu), for the Home page.
    static let loadSamples: [(Double, Double)] = [
        (0.32, 0.12), (0.36, 0.15), (0.44, 0.22), (0.4, 0.3), (0.52, 0.28), (0.48, 0.35),
        (0.6, 0.4), (0.55, 0.33), (0.68, 0.45), (0.62, 0.5), (0.74, 0.42), (0.66, 0.36),
        (0.8, 0.44), (0.7, 0.52), (0.64, 0.4), (0.72, 0.34), (0.78, 0.38), (0.7, 0.46),
        (0.82, 0.5), (0.76, 0.38),
    ]

    struct Scene {
        let name: String
        var tab: AgentsTab = .sessions
        var sessions: [AgentSession] = []
        var music = false
        var withoutNotch = false
        var hovering = false
        var agentsOpen = false
        var conversation = false
        var t3Chat = false
        var dictating = false
        var dictationText = ""
        var dictationStatus: String?
        /// Rendered through AppKit, which draws the selectable text views `ImageRenderer` can't.
        var live = false
        var hour = 14
        var usage = false
        /// Alerts off, so a waiting agent shows in the counts instead of blinking.
        var quiet = false
        var newSession = false
        /// Sample weather, calendar, system load, shelf and clipboard for the pages.
        var pages = false
        /// The Playing page's music browser, with recents.
        var browser = false
        /// Cider's queue on the Playing page.
        var queue = false
        /// The home page being customized, with the timer taken off.
        var homeEdit = false
        /// Cards of other sizes and kinds on the home page.
        var homeLayout: [HomeTile]?
        /// The calendar card listing today instead of the month.
        var calendarToday = false
        /// The Playing page in an instrumental break, its dots half lit.
        var interlude = false
        /// Activities the sessions had a moment ago, to trigger the done checkmark.
        var before: [AgentSession]?
    }

    static func render(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let geometry = NotchGeometry(
            screenFrame: screen,
            topLeftArea: CGRect(x: 0, y: 950, width: 663, height: 32),
            topRightArea: CGRect(x: 849, y: 950, width: 663, height: 32))

        let scenes = [
            Scene(name: "compact", music: true),
            Scene(name: "compact-pill", music: true, withoutNotch: true),
            Scene(
                name: "compact-agents", sessions: t3Sessions, music: true, usage: true, quiet: true),
            Scene(name: "expanded", music: true, hovering: true),
            Scene(
                name: "expanded-waiting",
                sessions: [
                    agent("b", "billing-api", .waitingForUser),
                    agent("w", "weather-app", .thinking),
                    agent("d", "docs-site", .waitingForUser),
                ],
                music: true, hovering: true),
            Scene(
                name: "status",
                sessions: [
                    agent("w", "weather-app", .thinking), agent("m", "ml-pipeline", .thinking),
                    agent("d", "docs-site", .idle), agent("b", "billing-api", .waitingForUser),
                    agent("x", "dotfiles", .idle),
                ], usage: true, quiet: true),
            Scene(
                name: "status-pill",
                sessions: [
                    agent("w", "weather-app", .thinking), agent("m", "ml-pipeline", .thinking),
                    agent("d", "docs-site", .idle), agent("b", "billing-api", .waitingForUser),
                    agent("x", "dotfiles", .idle),
                ], withoutNotch: true, usage: true, quiet: true),
            Scene(
                name: "compact-attention", sessions: [agent("b", "billing-api", .waitingForUser)],
                music: true),
            Scene(name: "permission", sessions: [askingAgent], hovering: true),
            Scene(name: "agents-sessions", sessions: listSessions, agentsOpen: true),
            Scene(name: "agents-t3-projects", sessions: t3Sessions, agentsOpen: true),
            Scene(
                name: "agents-conversation", sessions: listSessions, agentsOpen: true,
                conversation: true),
            Scene(name: "agents-t3-chat", sessions: t3Sessions, agentsOpen: true, t3Chat: true),
            Scene(
                name: "dictating", dictating: true,
                dictationText:
                    "So the thing I want to change is how the island opens when I hold the key, and the words show up while I am still talking"
            ),
            Scene(name: "dictating-start", dictating: true),
            Scene(name: "dictating-short", dictating: true, dictationText: "Send me the report"),
            Scene(name: "dictating-status", dictating: true, dictationStatus: "Cleaning up…"),
            Scene(
                name: "agents-live-t3", sessions: t3Sessions, agentsOpen: true, t3Chat: true,
                live: true),
            Scene(name: "agents-live-chat", sessions: listSessions, agentsOpen: true, live: true),
            Scene(name: "agents-new-session", agentsOpen: true, newSession: true),
            Scene(
                name: "agents-usage", tab: .usage, sessions: listSessions, agentsOpen: true,
                usage: true),
            Scene(name: "page-home", tab: .home, agentsOpen: true, pages: true),
            Scene(
                name: "page-home-today", tab: .home, agentsOpen: true, pages: true,
                calendarToday: true),
            Scene(
                name: "page-home-edit", tab: .home, agentsOpen: true, pages: true, homeEdit: true),
            Scene(
                name: "page-home-custom", tab: .home, music: true, agentsOpen: true, pages: true,
                homeLayout: [
                    HomeTile(.weather, columns: 2, rows: 1),
                    HomeTile(.playing, columns: 1, rows: 1),
                    HomeTile(.agents, columns: 1, rows: 1), HomeTile(.system, columns: 1, rows: 2),
                ]),
            Scene(
                name: "page-home-wide", tab: .home, agentsOpen: true, usage: true, pages: true,
                homeLayout: [
                    HomeTile(.calendar, columns: 2, rows: 2), HomeTile(.clock, columns: 1, rows: 1),
                    HomeTile(.usage, columns: 1, rows: 1),
                ]),
            Scene(name: "page-playing", tab: .playing, music: true, agentsOpen: true, pages: true),
            Scene(
                name: "page-playing-interlude", tab: .playing, music: true, agentsOpen: true,
                pages: true, interlude: true),
            Scene(name: "page-files", tab: .files, agentsOpen: true, pages: true),
            Scene(name: "page-clipboard", tab: .clipboard, agentsOpen: true, pages: true),
            Scene(name: "page-notes", tab: .notes, agentsOpen: true, pages: true),
            Scene(
                name: "page-music-browser", tab: .playing, music: true, agentsOpen: true,
                browser: true),
            Scene(
                name: "page-music-queue", tab: .playing, music: true, agentsOpen: true,
                queue: true),
        ]
        try write(
            AppIcon().frame(width: 512, height: 512), to: directory.appending(path: "AppIcon.png"))
        for scene in scenes {
            let sceneGeometry =
                scene.withoutNotch
                ? NotchGeometry(
                    screenFrame: screen, topLeftArea: nil, topRightArea: nil, visibleTop: 958)
                : geometry
            let model = makeModel(scene, geometry: sceneGeometry)

            let frame = NotchLayout.panelFrame(for: sceneGeometry)
            let view = NotchRootView(model: model)
                .frame(width: frame.width, height: frame.height)
                .background(
                    LinearGradient(
                        colors: [Color(hex: 0x3A2E6E), Color(hex: 0x1F4E79), Color(hex: 0x0F2A3F)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
            if scene.live {
                try writeLive(
                    view, size: frame.size, to: directory.appending(path: "\(scene.name).png"))
            } else {
                try write(view, to: directory.appending(path: "\(scene.name).png"))
            }
        }
        let settings = NotchModel(geometry: geometry)
        settings.settings.localDictation = true
        for page in [SettingsView.Page.dictation, .island] {
            try writeLive(
                SettingsView(model: settings, page: page)
                    .background(Color(nsColor: .windowBackgroundColor)),
                size: CGSize(width: 780, height: 600),
                to: directory.appending(path: "settings-\(page.rawValue.lowercased()).png"))
        }
        let claude = [
            "claude-opus-5-5": "Claude Opus 5.5",
            "claude-fable-5-2": "Claude Fable 5.2", "claude-haiku-5-5": "Claude Haiku 5.5",
        ]
        let picker = ModelPickerView(
            providers: [
                T3ProviderChoice(
                    id: "claudeAgent", name: "Claude", driver: "claudeAgent",
                    models: claude.sorted { $0.key < $1.key }.map {
                        T3ModelChoice(
                            id: $0.key, label: $0.value,
                            efforts: ["low", "medium", "high", "xhigh", "max"],
                            defaultEffort: "high", hasUltracode: true)
                    })
            ],
            selection: T3Selection(
                provider: "claudeAgent", model: "claude-fable-5-2", effort: "high",
                access: "full-access"),
            onPick: { _, _, _, _ in }, onClose: {}
        )
        .padding(20).background(Color(hex: 0x14131A))
        try writeLive(
            picker, size: CGSize(width: 520, height: 330),
            to: directory.appending(path: "model-picker.png"))
    }

    /// Made-up cover art: a synthwave sunset.
    static var sampleArtwork: NSImage? {
        let cover = ZStack {
            LinearGradient(
                colors: [Color(hex: 0x2B1055), Color(hex: 0xD53A9D), Color(hex: 0xF9A03F)],
                startPoint: .top, endPoint: .bottom)
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0xFFE29A), Color(hex: 0xFF6B6B)], startPoint: .top,
                        endPoint: .bottom)
                )
                .frame(width: 120, height: 120)
                .offset(y: 30)
            VStack(spacing: 6) {
                ForEach(0..<5) { row in
                    Rectangle().fill(Color(hex: 0x2B1055)).frame(height: CGFloat(2 + row))
                }
            }
            .offset(y: 70)
        }
        .frame(width: 240, height: 240)
        .clipped()
        let renderer = ImageRenderer(content: cover)
        renderer.scale = 2
        return renderer.nsImage
    }

    private static func writeLive(_ view: some View, size: CGSize, to url: URL) throws {
        let host = NSHostingView(rootView: view)
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(
            contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            throw CocoaError(.fileWriteUnknown)
        }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try png.write(to: url)
        print(url.path)
    }

    private static let liveTranscript: [TranscriptMessage] = [
        .init(id: "1", role: .user, text: "Why is the forecast screen slow?"),
        .init(
            id: "2", role: .assistant,
            text:
                "Two things stand out:\n\n- The **daily endpoint** is called once per row, not once per screen.\n- Images are decoded on the main thread.\n\nFix the first with `async let`:\n\n```\nasync let days = api.daily()\n```\n\nThen measure again. A second paragraph that is long enough to wrap onto more than one line in the panel, so the wrapping can be checked."
        ),
    ]

    static let sampleLyricsText = """
        [00:40.00] Up above the world so high
        [00:55.00] Neon lights are fading into the rain
        [01:05.00] Like a diamond in the sky
        [01:20.00] Chasing the skyline until the morning comes
        [01:35.00] Hold on to the night
        [01:50.00] One more mile
        [02:05.00] And we are home
        """

    /// The sample lyrics with the line at 1:05 timed word by word, as Apple's lyrics are.
    static func wordSyncedSample() -> Lyrics? {
        guard let plain = Lyrics(lrc: sampleLyricsText) else { return nil }
        let words = ["Like", "a", "diamond", "in", "the", "sky"]
        let timed = words.enumerated().map {
            Lyrics.Word(
                time: 68.5 + Double($0.offset) * 0.9, end: 69.4 + Double($0.offset) * 0.9,
                text: $0.element)
        }
        return Lyrics(
            lines: plain.lines.map {
                $0.time == 65 ? Lyrics.Line(time: 65, text: $0.text, words: timed) : $0
            })
    }

    static func makeModel(_ scene: Scene, geometry sceneGeometry: NotchGeometry) -> NotchModel {
        let model = NotchModel(geometry: sceneGeometry)
        model.renderingStill = true
        model.installedHooks = [.claude]
        model.tab = scene.tab
        model.clockOverride = Calendar.current.date(
            bySettingHour: scene.hour, minute: 10, second: 0, of: Date())
        if scene.music {
            model.artwork = sampleArtwork
            model.accent = Color(hex: 0xF2A65A)
            model.nowPlaying = NowPlaying(
                title: "Midnight Drive", artist: "Neon Coast, Lumen", duration: 214,
                elapsed: 71, sampledAt: Date(), isPlaying: true,
                bundleID: "com.spotify.client")
            if scene.hovering {
                model.lyrics = Lyrics(lrc: "[01:05.00] Neon lights are fading into the rain")
            }
        }
        if let before = scene.before { model.codeSessions = before }
        model.chatSessions = scene.sessions.filter { $0.kind == .chat }
        model.codeSessions = scene.sessions.filter { $0.kind == .code }
        if scene.conversation {
            model.selectedSessionID = "a"
            model.transcript = sampleTranscript
            model.quote.attached = ("the forecast screen shows 7 days", "Can it show 14?")
        }
        model.providerInstances = [
            "claudeAgent": ProviderInstance(id: "claudeAgent", driver: "claudeAgent"),
            "claude_work": ProviderInstance(
                id: "claude_work", driver: "claudeAgent", displayName: "Work",
                accentColor: "#3b82f6"),
            "codex": ProviderInstance(id: "codex", driver: "codex"),
            "gemini": ProviderInstance(id: "gemini", driver: "gemini"),
        ]
        if scene.quiet { model.settings.alertWhenNeeded = false }
        model.t3SettledCount = 12
        model.settings.calendarShowsToday = scene.calendarToday
        model.homeEditing = scene.homeEdit
        if let layout = scene.homeLayout { model.settings.homeLayout = layout }
        if scene.homeEdit {
            model.settings.homeLayout = HomeLayout.standard.filter { $0.widget != .timer }
                .map { HomeTile($0.widget, tall: true) }
        }
        if scene.dictating {
            model.dictating = true
            model.dictationText = scene.dictationText
            model.dictationStatus = scene.dictationStatus
            model.dictationLevels = [0.2, 0.5, 0.9, 0.6, 0.8, 0.3, 0.5]
        }
        if scene.live {
            model.renderingStill = false
            model.selectedSessionID = "a"
            model.transcript = liveTranscript
            model.quote.selection = "The daily endpoint is called once per row"
        }
        if scene.t3Chat {
            model.selectedSessionID = "t3:a"
            model.transcript = sampleTranscript
            model.t3Connected = true
            model.t3Providers = [
                T3ProviderChoice(
                    id: "claudeAgent", name: "Claude", driver: "claudeAgent",
                    models: [
                        T3ModelChoice(
                            id: "claude-fable-5-2", label: "Claude Fable 5.2",
                            efforts: ["low", "medium", "high"], defaultEffort: "high")
                    ])
            ]
            model.composerAttachments = [
                ComposerAttachment(
                    name: "screenshot.png", mimeType: "image/png", isImage: false,
                    data: Data([1]))
            ]
        }
        if scene.usage {
            model.t3Connected = true
            model.providerInstances = [
                "claudeAgent": ProviderInstance(id: "claudeAgent", driver: "claudeAgent"),
                "codex": ProviderInstance(id: "codex", driver: "codex"),
                "antigravity": ProviderInstance(id: "antigravity", driver: "antigravity"),
            ]
            model.subscriptionUsage = sampleUsage
            model.remoteProviderInstances = [
                "workstation:claudeAgent": ProviderInstance(
                    id: "workstation:claudeAgent", driver: "claudeAgent",
                    displayName: "Workstation",
                    environment: "Studio PC"),
                "workstation:antigravity": ProviderInstance(
                    id: "workstation:antigravity", driver: "antigravity",
                    displayName: "Antigravity", environment: "Studio PC"),
            ]
        }
        if scene.queue {
            model.nowPlaying?.bundleID = CiderPlayback.bundleID
            model.nowPlaying?.trackURI = "2"
            model.musicQueueCurrent = 1
            model.musicQueueOpen = true
            model.musicQueue = [
                MusicItem(
                    kind: .song, id: "1", title: "Give Life Back to Music", subtitle: "Daft Punk"),
                MusicItem(kind: .song, id: "2", title: "The Game of Love", subtitle: "Daft Punk"),
                MusicItem(kind: .song, id: "3", title: "Giorgio by Moroder", subtitle: "Daft Punk"),
                MusicItem(kind: .song, id: "4", title: "Within", subtitle: "Daft Punk"),
                MusicItem(
                    kind: .song, id: "5", title: "Instant Crush",
                    subtitle: "Daft Punk & Julian Casablancas"),
            ]
        }
        if scene.browser {
            model.musicBrowserOpen = true
            model.musicRecents = [
                MusicItem(
                    kind: .playlist, id: "1", title: "Deep Focus", subtitle: "Apple Music Chill"),
                MusicItem(
                    kind: .playlist, id: "2", title: "Êxitos de Natal",
                    subtitle: "Apple Music Festas"),
                MusicItem(
                    kind: .album, id: "3", title: "Random Access Memories", subtitle: "Daft Punk"),
                MusicItem(kind: .album, id: "4", title: "Discovery", subtitle: "Daft Punk"),
                MusicItem(kind: .single, id: "5", title: "Unfazed.", subtitle: "Season 25"),
            ]
        }
        if scene.pages {
            fillPages(model, now: Date())
            model.lyrics = Self.wordSyncedSample()
        }
        if scene.interlude {
            model.lyrics = model.lyrics?.withInterludes()
            model.nowPlaying?.elapsed = 77.5
        }
        if scene.newSession {
            model.newSessionOpen = true
            model.availableAgents = NewSession.Agent.allCases
            model.recentProjects = [
                "~/code/weather-app", "~/code/billing-api", "~/code/landing-page",
                "~/code/dotfiles", "~/code/ml-pipeline",
            ]
            model.newSessionDirectory = "~/code/weather-app"
        }
        if scene.hovering { model.isHovering = true }
        if scene.agentsOpen { model.agentsOpen = true }
        return model
    }

    static func fillPages(_ model: NotchModel, now: Date) {
        let json = """
            {"utc_offset_seconds":32400,"current":{"temperature_2m":51.6,"weather_code":63},
             "hourly":{"time":["2026-10-03T18:00","2026-10-03T19:00","2026-10-03T20:00","2026-10-03T21:00"],
               "temperature_2m":[51.6,52,52.4,53],"weather_code":[63,63,61,61]},
             "daily":{"time":["2026-10-03","2026-10-04","2026-10-05","2026-10-06"],
               "weather_code":[63,3,61,80],"temperature_2m_max":[56,64,54,64],
               "temperature_2m_min":[51,53,49,49]}}
            """
        model.forecast = Forecast(json: Data(json.utf8))
        model.place = "Tokyo"
        model.agenda = [
            AgendaEvent(
                id: "1", title: "Design review", start: now - 14 * 60, end: now + 46 * 60,
                meeting: URL(string: "https://meet.google.com/abc-defg-hij")),
            AgendaEvent(id: "2", title: "1:1 with Sam", start: now + 20 * 60, end: now + 50 * 60),
        ]
        model.cpuLoad = 0.76
        model.gpuLoad = 0.38
        model.memoryUsed = 10_300_000_000
        model.busyDays = [2, 5, 9, 10, 16, 18, 23, 29]
        for (cpu, gpu) in Self.loadSamples + Self.loadSamples {
            model.cpuHistory.add(cpu)
            model.gpuHistory.add(gpu)
        }
        model.battery = BatteryState(level: 0.82, charging: true, minutes: 38)
        let now = Date()
        model.appleNotes = [
            AppleNote(
                id: "1", name: "Launch week", folder: "Notes",
                modified: now.addingTimeInterval(-600)),
            AppleNote(
                id: "2", name: "Groceries", folder: "Notes", modified: now.addingTimeInterval(-7200)
            ),
            AppleNote(
                id: "3", name: "Trip to Porto", folder: "Travel",
                modified: now.addingTimeInterval(-90000)),
            AppleNote(
                id: "4", name: "Book ideas", folder: "Notes",
                modified: now.addingTimeInterval(-400000)),
        ]
        model.selectedNoteID = "1"
        model.noteBody = AppleNotes.attributed(
            html: "<div><h1>Launch week</h1></div><div>Ship the <b>notes page</b> and move the "
                + "<i>launch checklist</i> to the shared doc.</div><div><br></div>"
                + "<div><h3>Thursday</h3></div><ul><li>Ask Afonso about the DMG icon</li>"
                + "<li>Record the demo</li></ul>")
        model.staged = [
            "/System/Applications/Notes.app", "/System/Applications/Calendar.app",
            "/System/Applications/Mail.app",
        ].map { URL(fileURLWithPath: $0) }
        for text in [
            "#5E5CE6", "https://example.com/quarterly-plan",
            "Design review notes — move the launch checklist to Thursday",
        ] {
            model.clipboard.add(ClipItem(text: text))
        }
        model.clipboard.togglePin(model.clipboard.items[1].id)
        model.clipboard.add(ClipItem(imageData: Data(), caption: "1920 × 1080"))
    }

    private static func write(_ view: some View, to url: URL) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let tiff = renderer.nsImage?.tiffRepresentation,
            let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: url)
        print(url.path)
    }

    static func agent(
        _ id: String, _ project: String, _ activity: AgentActivity,
        kind: AgentSession.Kind = .code, minutesAgo: Double = 3
    ) -> AgentSession {
        let now = Date()
        return AgentSession(
            id: id, kind: kind, title: kind == .chat ? project : nil,
            cwd: kind == .code ? "~/code/\(project)" : nil, transcriptPath: "/dev/null",
            activity: activity, startedAt: now.addingTimeInterval(-minutesAgo * 60),
            updatedAt: now.addingTimeInterval(-minutesAgo * 20))
    }

    /// A made-up workspace for the demos: one folder per project, each with the logo T3 Code
    /// would show for it. Nothing in it is a real project or chat. Run `preview` from the repo
    /// root, where `docs/preview-assets` holds the logos.
    static let fakeEnvironment: [String: URL] = {
        let root = FileManager.default.temporaryDirectory.appending(path: "gamut-fake-environment")
        var folders: [String: URL] = [:]
        for name in ["Hopper", "Giz", "Gamut"] {
            let folder = root.appending(path: name, directoryHint: .isDirectory)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let logo = folder.appending(path: "favicon.png")
            let source = URL(fileURLWithPath: "docs/preview-assets/\(name.lowercased()).png")
            if !FileManager.default.fileExists(atPath: logo.path) {
                try? FileManager.default.copyItem(at: source, to: logo)
            }
            folders[name] = folder
        }
        return folders
    }()

    static func t3Thread(
        _ id: String, _ title: String, project: String, environment: String = "Studio MacBook",
        instance: String = "claudeAgent", model: String = "Fable 5.2",
        effort: String? = "high", _ activity: AgentActivity, minutesAgo: Double
    ) -> AgentSession {
        let updated = Date().addingTimeInterval(-minutesAgo * 60)
        let folder = fakeEnvironment[project]
        var session = AgentSession(
            id: "t3:\(id)", title: title, cwd: folder?.path ?? "~/code/\(project)",
            provider: .t3, activity: activity, startedAt: updated, updatedAt: updated)
        session.project = project
        session.projectIcon = folder.flatMap { ProjectIcon.find(inProject: $0.path) }
        session.environment = environment
        session.providerInstance = instance
        session.model = model
        session.effort = effort
        return session
    }

    /// T3 Code threads from two computers, filed under their projects.
    static var t3Sessions: [AgentSession] {
        [
            t3Thread("a", "Fix the onboarding flow", project: "Hopper", .thinking, minutesAgo: 0),
            t3Thread(
                "c", "Add dark mode tokens", project: "Giz", environment: "Work Mac",
                instance: "claude_work", model: "Opus 5.5", effort: "medium",
                .usingTool("Edit"), minutesAgo: 1),
            t3Thread(
                "d", "Draft the release notes", project: "Giz", environment: "Work Mac",
                instance: "codex", model: "GPT 6.2 Astra", .waitingForUser, minutesAgo: 2),
            t3Thread(
                "e", "Smooth the tab transitions", project: "Gamut", instance: "gemini",
                model: "Gemini 4 Neon", .usingTool("Bash"), minutesAgo: 1),
            t3Thread("f", "Review clipboard privacy", project: "Gamut", .idle, minutesAgo: 90),
        ]
    }

    static var askingAgent: AgentSession {
        var session = agent("b", "billing-api", .waitingForUser)
        session.permission = PermissionPrompt(tool: "Bash", detail: "rm -rf .build && swift test")
        return session
    }

    private static var planningAgent: AgentSession {
        var session = agent("a", "weather-app", .usingTool("Bash"))
        session.tasks.apply(
            .replaceAll(
                [
                    .init(id: "0", title: "Add model", status: .completed),
                    .init(id: "1", title: "Fetch forecast", status: .completed),
                    .init(
                        id: "2", title: "Write view", activeForm: "Writing the view",
                        status: .inProgress),
                    .init(id: "3", title: "Run tests", status: .pending),
                ]))
        return session
    }

    private static var finishedAgent: AgentSession {
        var session = agent("d", "dotfiles", .idle, minutesAgo: 12)
        session.changes.record(FileChange(path: "~/.zshrc", added: 18, removed: 31))
        session.changes.record(FileChange(path: "~/.gitconfig", added: 4, removed: 2))
        return session
    }

    /// Small enough to fit the list without scrolling.
    static let listSessions = [
        planningAgent,
        agent("b", "billing-api", .waitingForUser, minutesAgo: 1),
        agent("c", "Trip ideas", .responding, kind: .chat),
        finishedAgent,
    ]

    private static var delegatingAgent: AgentSession {
        var session = agent("f", "ml-pipeline", .usingTool("Agent"))
        session.subagents = 2
        return session
    }

    private static var sampleUsage: [AccountUsage] {
        let now = Date()
        return [
            AccountUsage(
                id: "claudeAgent",
                windows: [
                    UsageWindow(
                        key: "five_hour", utilization: 0.29, resetsAt: now.addingTimeInterval(8_040)
                    ),
                    UsageWindow(
                        key: "seven_day", utilization: 0.74,
                        resetsAt: now.addingTimeInterval(2 * 86_400 + 5_400)),
                ], asOf: now.addingTimeInterval(-120)),
            AccountUsage(
                id: "codex",
                windows: [
                    UsageWindow(
                        key: "five_hour", utilization: 0.14,
                        resetsAt: now.addingTimeInterval(11_400)
                    ),
                    UsageWindow(
                        key: "seven_day", utilization: 0.22,
                        resetsAt: now.addingTimeInterval(5 * 86_400)),
                ], asOf: now.addingTimeInterval(-60)),
            AccountUsage(
                id: "antigravity",
                windows: [
                    UsageWindow(
                        key: "gemini-5h", utilization: 0.08,
                        resetsAt: now.addingTimeInterval(16_200), label: "5-hour",
                        group: "Gemini Models"),
                    UsageWindow(
                        key: "gemini-weekly", utilization: 0.02,
                        resetsAt: now.addingTimeInterval(6 * 86_400), label: "Weekly",
                        group: "Gemini Models"),
                ], asOf: now.addingTimeInterval(-60)),
        ]
    }

    private static let sampleTranscript: [TranscriptMessage] = [
        .init(id: "1", role: .user, text: "Add a 7-day forecast screen"),
        .init(
            id: "2", role: .assistant, text: "I'll add a ForecastView fed by the daily endpoint."),
        .init(id: "3", role: .tool, text: "Sources/Weather/API.swift", tool: "Read"),
        .init(id: "4", role: .tool, text: "Sources/Weather/ForecastView.swift", tool: "Write"),
        .init(id: "5", role: .tool, text: "swift test", tool: "Bash"),
        .init(
            id: "6", role: .assistant,
            text: "Done: the forecast screen shows 7 days with highs, lows and icons. Tests pass."),
    ]
}
