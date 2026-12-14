import AppKit
import GamutCore
import Observation
import ServiceManagement
import SwiftUI

struct T3Selection: Equatable {
    var provider: String
    var model: String
    var effort: String?
    var ultracode = false
    /// The thread's runtime mode (`full-access`, …); T3 Code only lets its own app change it.
    var access: String?
}

/// Quoting part of an answer: first selected, then commented on, then attached to the reply.
struct QuoteState: Equatable {
    /// What is selected right now, offered through the Quote button.
    var selection: String?
    /// The comment box is open for this text.
    var composing: String?
    var note = ""
    /// The quote that goes with the next reply, with the comment on it.
    var attached: (text: String, note: String)?

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.selection == rhs.selection && lhs.composing == rhs.composing && lhs.note == rhs.note
            && lhs.attached?.text == rhs.attached?.text && lhs.attached?.note == rhs.attached?.note
    }
}

enum AgentsTab: Hashable, CaseIterable {
    case home
    case playing
    case sessions
    case files
    case clipboard
    case notes
    case usage
}

/// Single source of truth for everything the notch shows.
@MainActor
@Observable
final class NotchModel {
    /// The geometry of the display being used: the one the pointer is on.
    var geometry: NotchGeometry
    /// That display; the island on every other one shows what it would at rest.
    var activeDisplay: CGDirectDisplayID = 0

    var settings: GamutSettings {
        didSet {
            guard settings != oldValue else { return }
            do {
                try settings.save(to: .standard)
            } catch {
                log.error("saving settings failed: \(error)")
            }
            refreshSessions()
            updateMode()
            if settings.showMusic != oldValue.showMusic
                || settings.showExtraPlayers != oldValue.showExtraPlayers
                || settings.ciderToken != oldValue.ciderToken
            {
                onPlaybackSettingsChange()
            }
            if (settings.privacyMode && !oldValue.privacyMode)
                || (!settings.answerPermissions && oldValue.answerPermissions)
            {
                onReleasePermissionRequests()
            }
            if settings.islandDisplays != oldValue.islandDisplays { onDisplaysChange() }
            if settings.keepClipboardHistory != oldValue.keepClipboardHistory {
                onClipboardSettingChange()
            }
            if settings.privacyMode != oldValue.privacyMode {
                if settings.privacyMode {
                    selectedSessionID = nil
                    keyboardSessionID = nil
                }
                onPanelChange()
            }
        }
    }

    var nowPlaying: NowPlaying? { didSet { updateMode() } }
    var artwork: NSImage?
    /// Synced lyrics of the playing track, when lrclib.net has them.
    var lyrics: Lyrics?
    /// The playing album's motion artwork (Cider only), when Apple has made one.
    var animatedCover: URL?
    var motionCover: URL? { settings.animatedCovers ? animatedCover : nil }
    var accent: Color = .white
    var waveformLevels: [Double]?

    private(set) var launchAtLogin = LaunchAtLogin.unavailable
    private(set) var launchAtLoginError: String?

    var codeSessions: [AgentSession] = [] { didSet { refreshSessions() } }
    var chatSessions: [AgentSession] = [] { didSet { refreshSessions() } }
    var t3Sessions: [AgentSession] = [] { didSet { refreshSessions() } }
    /// Threads T3 Code has settled; the list only says how many.
    var t3SettledCount = 0
    /// The accounts T3 Code knows, with the names and colors the user gave them.
    var providerInstances: [String: ProviderInstance] = [:]
    /// Active provider accounts discovered on linked T3 Code environments, keyed by `<env>:<id>`.
    var remoteProviderInstances: [String: ProviderInstance] = [:]
    /// Local and remote provider accounts together (local wins on conflict).
    var allProviderInstances: [String: ProviderInstance] {
        remoteProviderInstances.merging(providerInstances) { _, local in local }
    }
    /// Project groups folded shut in the sessions list.
    var collapsedProjects: Set<String> = []
    /// What the panel shows: chats first, without the ones the user removed.
    private(set) var sessions: [AgentSession] = []
    var waitingCount: Int {
        settings.privacyMode ? 0 : sessions.filter { $0.activity == .waitingForUser }.count
    }
    @ObservationIgnored private var dismissals = Dismissals()

    /// Code session whose conversation is open in the sessions tab.
    var selectedSessionID: String? {
        didSet {
            guard selectedSessionID != oldValue else { return }
            transcript = []
            t3Subagents = []
            quote = QuoteState()
            composerAttachments = []
            t3Selection = nil
            replyError = nil
            chatReplyDraft = ""
            chatReplyError = nil
            if selectedSessionID != nil { newSessionOpen = false }
            onPanelChange()
        }
    }
    var transcript: [TranscriptMessage] = []
    /// Gamut is approved in T3 Code, so it can stop, steer, attach and switch models.
    var t3Connected = false
    var sessionFilter = SessionFilter.all
    /// The sign-in code T3 Code's approval page asks for while Gamut connects.
    var t3SignInCode: String?
    /// A dictation app (OpenWhispr) is recording.
    var dictating = false { didSet { if dictating != oldValue { updateMode() } } }
    /// What Gamut's own dictation has heard so far, and what it is doing now (or a problem).
    var dictationText = ""
    var dictationStatus: String?
    /// Loudness of the last moments of the microphone, 0...1, for the bars.
    var dictationLevels: [Float] = []
    var dictationRows: Int {
        Dictation.rows(text: dictationText, hasStatus: dictationStatus != nil)
    }
    /// Progress of a model download started from the settings.
    var dictationProgress: String?
    /// The user's languages Apple's built-in speech model can transcribe.
    var appleSpeechLocales: [String] = []
    /// `dictationProgress` is an error, not a download underway: nothing is busy.
    var dictationFailed = false
    /// The key recorder in the settings is waiting for a key, so dictation must not react.
    var capturingDictationKey = false
    @ObservationIgnored var dictationControl: DictationController?
    var t3Providers: [T3ProviderChoice] = []
    /// The open T3 thread's provider, model and effort.
    var t3Selection: T3Selection?
    var composerAttachments: [ComposerAttachment] = []
    @ObservationIgnored var t3Control: T3Controller?
    /// Part of an answer the user selected to quote in the reply.
    var quote = QuoteState()
    /// The open T3 thread's subagents, newest last.
    var t3Subagents: [T3Subagent] = []
    var replyDraft = ""
    var replyError: String?
    var chatReplyDraft = ""
    var chatReplyError: String?
    var chatReplySending = false
    /// Sessions with a `claude -p --resume` run in flight.
    var replyingSessionIDs: Set<String> = []
    /// Row under the pointer in the sessions list; it reveals the remove button.
    var hoveredSessionID: String?
    var keyboardSessionID: String?
    var terminalError: String?
    /// Agent under the pointer in the office.
    var officeHoverID: String?

    var agentsOpen = false {
        didSet {
            if agentsOpen || oldValue { attention.acknowledge() }
            if !agentsOpen {
                terminalError = nil
                keyboardSessionID = nil
            }
            updateMode()
            if agentsOpen != oldValue { onPanelChange() }
        }
    }
    @ObservationIgnored private var attention = AttentionTracker()
    @ObservationIgnored private var reminderTimer: Timer?
    /// What the island is calling the user about, if anything.
    private(set) var signal: AttentionTracker.Signal?
    var isHovering = false { didSet { updateMode() } }
    var tab: AgentsTab = .sessions {
        didSet { if tab != oldValue { onPanelChange() } }
    }
    /// The sessions tab shows the form for starting a new session.
    var newSessionOpen = false
    var newSessionAgent: NewSession.Agent = .claude
    /// Agents found on this Mac, filled in when the form opens.
    var availableAgents: [NewSession.Agent] = []
    var newSessionDirectory: String?
    var newSessionPrompt = ""
    var newSessionError: String?
    /// Folders Claude Code ran in lately, offered when starting a session.
    var recentProjects: [String] = []
    /// Folders that are projects in T3 Code: a thread can only start in one of those.
    var t3Projects: [String] = []
    var newSessionFolders: [String] {
        newSessionAgent == .t3 ? t3Projects : recentProjects
    }
    // MARK: Home, files and clipboard pages
    var forecast: Forecast?
    /// The city the forecast is for, or what stops it: no permission, no network.
    var place: String?
    var weatherNote: String?
    var agenda: [AgendaEvent] = []
    var calendarNote: String?
    var countdown = Countdown()
    /// CPU, GPU and memory, 0...1; nil until the first sample.
    var cpuLoad: Double?
    var gpuLoad: Double?
    var memoryUsed: UInt64 = 0
    var cpuHistory = LoadHistory()
    var gpuHistory = LoadHistory()
    /// When the last load sample came in: the charts scroll smoothly from it to the next.
    var loadSampledAt = Date.distantPast
    /// Days of this month with something on the calendar.
    var busyDays: Set<Int> = []
    /// The home page is in edit mode: cards can be moved, resized, removed and added.
    var homeEditing = false
    var battery: BatteryState?
    /// The Playing page's browser: search and recents in the player chosen at the top.
    var musicBrowserOpen = false
    /// What the browser searches: the service picked in Settings.
    var musicSource: MusicSource { settings.musicProvider }
    var musicQuery = ""
    var musicResults: [MusicItem] = []
    var musicRecents: [MusicItem] = []
    var musicBusy = false
    /// Cider's play queue, in order, while the Playing page shows it.
    var musicQueueOpen = false
    var musicQueue: [MusicItem] = []
    /// Where the playing track sits in `musicQueue`.
    var musicQueueCurrent: Int?
    var musicNote: String?
    /// The Notes page: the notes of the macOS Notes app and the one open in the editor.
    var appleNotes: [AppleNote] = []
    var selectedNoteID: String?
    /// The open note as rich text; `noteRevision` changes whenever it is replaced from outside
    /// the editor (opened, renamed), so the editor knows to reload it.
    var noteBody: NSAttributedString?
    var noteRevision = 0
    var noteEditable = true
    var renamingNoteID: String?
    /// Why the list is empty or the note can't be shown, e.g. no Automation permission.
    var notesStatus: String?
    /// Files dropped on the Files page; the files stay where they are.
    var staged: [URL] = []
    var clipboard = ClipboardHistory()
    var clipQuery = ""
    /// What the updater last said, for Settings.
    var updateStatus: String?
    /// Release notes from GitHub by version: the installed one and the latest.
    var releaseNotes: [String: String] = [:]
    var latestVersion: String?
    @ObservationIgnored private var countdownEnd: Timer?
    @ObservationIgnored var onClipboardSettingChange: () -> Void = {}
    /// The displays the island may use changed: it moves if it has to.
    @ObservationIgnored var onDisplaysChange: () -> Void = {}
    @ObservationIgnored var onChooseFiles: () -> Void = {}
    @ObservationIgnored var onCheckForUpdates: () -> Void = {}
    @ObservationIgnored var onPasteClip: (ClipItem) -> Void = { _ in }

    func startCountdown(_ seconds: TimeInterval) {
        countdown.start(seconds, now: Date())
        scheduleCountdownEnd()
    }

    func toggleCountdownPause() {
        if countdown.isPaused {
            countdown.resume(now: Date())
            scheduleCountdownEnd()
        } else {
            countdown.pause(now: Date())
            countdownEnd?.invalidate()
        }
    }

    func resetCountdown() {
        countdown.reset()
        countdownEnd?.invalidate()
    }

    private func scheduleCountdownEnd() {
        countdownEnd?.invalidate()
        guard let left = countdown.remaining(at: Date()) else { return }
        countdownEnd = Timer.scheduledTimer(withTimeInterval: left, repeats: false) {
            [weak self] _ in
            MainActor.assumeIsolated {
                NSSound(named: "Glass")?.play()
                self?.countdown.reset()
            }
        }
    }

    func stage(_ urls: [URL]) {
        for url in urls where url.isFileURL && !staged.contains(url) { staged.append(url) }
    }

    func unstage(_ url: URL) { staged.removeAll { $0 == url } }

    /// Today's work and spend, filled in while the boss tab is open.
    var bossReport: BossReport?
    /// Subscription limits as T3 Code last logged them, filled in while the usage tab is open.
    var subscriptionUsage: [AccountUsage] = []
    /// Every active account T3 Code knows (local and on linked computers), merged across machines
    /// when provider driver and display name match.
    var usageAccounts: [UsageAccount] {
        SubscriptionUsage.mergedAccounts(
            reported: subscriptionUsage, local: providerInstances, remote: remoteProviderInstances)
    }
    /// The 5-hour window the resting island rings, with the account it belongs to.
    var workingCount: Int { sessions.filter { $0.activity.isWorking }.count }
    /// Sessions that have nothing left to do: finished, or idle until the user comes back.
    var doneCount: Int {
        sessions.filter { $0.activity == .idle || $0.activity == .finished }.count
    }
    /// Agents worth showing: working, waiting, or active in the last ten minutes.
    var agentsActive: Bool {
        !sessions.isEmpty
            && StatusLayout.agentsActive(
                working: workingCount > 0, waiting: waitingCount > 0,
                lastActivity: sessions.map(\.updatedAt).max(), now: Date())
    }
    /// Whether agents join the compact music pill.
    var showCompactAgents: Bool { agentsActive && !settings.privacyMode }
    /// Extra width each ear of the music island gets when agents join: the music (artwork and
    /// waveform) takes the left ear, the counts and limit ring the right one.
    var compactExtraWidth: CGFloat {
        guard showCompactAgents else { return 0 }
        let music: CGFloat = 80
        let agents =
            StatusLayout.countsWidth(working: workingCount, waiting: waitingCount, done: doneCount)
            + StatusLayout.limitWidth(percent: limitPercent) + 30 + (signal == nil ? 0 : 20)
        let ear = (geometry.panel.size.width - geometry.notch.width) / 2
        return max(0, max(music, agents) - ear)
    }
    /// Total width of the compact music pill on a display without a hardware notch.
    var compactPillWidth: CGFloat {
        StatusLayout.compactPillWidth(
            agentsActive: agentsActive, working: workingCount, waiting: waitingCount,
            done: doneCount, percent: limitPercent, hasSignal: signal != nil,
            privacy: settings.privacyMode)
    }
    private var limitPercent: Int? {
        statusRing.map { Int(($0.window.remaining(at: Date()) * 100).rounded()) }
    }
    /// Width of each ear of the resting island, so it grows only as far as its content needs.
    var statusEarWidth: CGFloat {
        StatusLayout.earWidth(
            working: workingCount, waiting: waitingCount, done: doneCount,
            percent: limitPercent,
            privacy: settings.privacyMode)
    }
    /// Total width of the resting pill on a display without a hardware notch.
    var statusPillWidth: CGFloat {
        StatusLayout.statusPillWidth(
            working: workingCount, waiting: waitingCount, done: doneCount,
            percent: limitPercent, privacy: settings.privacyMode)
    }
    var statusRing: (instance: ProviderInstance, window: UsageWindow)? {
        let pick =
            subscriptionUsage.first { $0.id == settings.statusAccount }
            ?? subscriptionUsage.first { $0.id == "claudeAgent" } ?? subscriptionUsage.first
        guard let pick, let window = pick.windows.first(where: \.isFiveHour)
        else { return nil }
        return (T3Providers.instance(pick.id, in: allProviderInstances), window)
    }
    var installedHooks: Set<AgentProvider> = []

    private(set) var mode: NotchMode = .hidden
    /// What a display the pointer is not on shows when `mode` is one of the open states.
    private(set) var restingMode: NotchMode = .hidden

    @ObservationIgnored var onCommand: (MediaCommand) -> Void = { _ in }
    @ObservationIgnored var onMusicQuery: () -> Void = {}
    @ObservationIgnored var onMusicPlay: (MusicItem) -> Void = { _ in }
    @ObservationIgnored var onQueueRefresh: () -> Void = {}
    @ObservationIgnored var onNotesRefresh: () -> Void = {}
    @ObservationIgnored var onNoteOpen: (String) -> Void = { _ in }
    @ObservationIgnored var onNoteEdit: (NSAttributedString) -> Void = { _ in }
    @ObservationIgnored var onNoteCreate: () -> Void = {}
    @ObservationIgnored var onNoteRename: (String, String) -> Void = { _, _ in }
    @ObservationIgnored var onNoteDelete: (String) -> Void = { _ in }
    @ObservationIgnored var onQueueJump: (Int) -> Void = { _ in }
    @ObservationIgnored var onPlaybackSettingsChange: () -> Void = {}
    @ObservationIgnored var onInstallHooks: (AgentProvider) -> Void = { _ in }
    @ObservationIgnored var onRemoveHooks: (AgentProvider) -> Void = { _ in }
    @ObservationIgnored var onOpenSettings: () -> Void = {}
    @ObservationIgnored var onOpenChat: (AgentSession) -> Void = { _ in }
    @ObservationIgnored var onChatReply: (String, String) -> Void = { _, _ in }
    @ObservationIgnored var onOpenTerminal: (TerminalTab) -> Void = { _ in }
    @ObservationIgnored var onOpenLink: (URL) -> Void = { _ in }
    @ObservationIgnored var onReply: (String, AgentSession) -> Void = { _, _ in }
    @ObservationIgnored var onStartSession: (NewSession.Agent, String, String?) -> Void = {
        _, _, _ in
    }
    @ObservationIgnored var onChooseFolder: () -> Void = {}
    @ObservationIgnored var onPermission: (String, UUID, PermissionDecision) -> Void = { _, _, _ in
    }
    @ObservationIgnored var onHaptic: (HapticCue) -> Void = { _ in }
    @ObservationIgnored var onReleasePermissionRequests: () -> Void = {}
    @ObservationIgnored var onModeChange: (NotchMode) -> Void = { _ in }
    @ObservationIgnored var onWaveformActivity: (Bool) -> Void = { _ in }
    /// The panel opened or closed, or switched tab or conversation.
    @ObservationIgnored var onPanelChange: () -> Void = {}
    @ObservationIgnored var onTranscriptHook: (String) -> Void = { _ in }
    /// Fixed time for the office's day/night cycle; only the preview command sets it.
    @ObservationIgnored var clockOverride: Date?
    /// Set by the preview command: `ImageRenderer` can't draw AppKit-backed controls such as
    /// menus and text fields, so views swap in static stand-ins.
    @ObservationIgnored var renderingStill = false

    init(geometry: NotchGeometry, settings: GamutSettings = GamutSettings()) {
        self.geometry = geometry
        self.settings = settings
    }

    func refreshLaunchAtLogin() {
        guard Bundle.main.bundleURL.pathExtension == "app" else {
            launchAtLogin = .unavailable
            return
        }
        let system = LaunchAtLogin(SMAppService.mainApp.status)
        // macOS doesn't know builds that aren't notarized; a LaunchAgent stands in for them.
        launchAtLogin = system == .unavailable ? (LoginAgent.isInstalled() ? .on : .off) : system
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        refreshLaunchAtLogin()
        guard let change = launchAtLogin.change(to: enabled) else { return }
        defer { refreshLaunchAtLogin() }
        let viaAgent = LaunchAtLogin(SMAppService.mainApp.status) == .unavailable
        do {
            switch change {
            case .register:
                if viaAgent {
                    try LoginAgent.install(appPath: Bundle.main.bundleURL.path)
                } else {
                    try SMAppService.mainApp.register()
                }
            case .unregister:
                if viaAgent {
                    try LoginAgent.remove()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            launchAtLoginError = error.localizedDescription
            log.error("updating launch at login failed: \(error)")
        }
    }

    /// Height of the agents panel below the notch: the list asks for what its rows need, the
    /// conversation, usage and new-session screens keep the standard size.
    var agentsBody: CGFloat {
        guard selectedSession == nil, !newSessionOpen, !settings.privacyMode else {
            return NotchLayout.agentsSize.height
        }
        switch tab {
        case .sessions:
            guard !sessions.isEmpty else { return NotchLayout.agentsSize.height }
            let groups = SessionGroups(sessions.filter(sessionFilter.matches))
            return AgentsLayout.bodyHeight(
                sectionRows: groups.sectionRows(collapsed: collapsedProjects))
        case .usage:
            return AgentsLayout.usageHeight(windowCounts: usageAccounts.map(\.windows.count))
        case .clipboard:
            return AgentsLayout.clipboardHeight(items: clipboard.matching(clipQuery).count)
        case .files:
            return AgentsLayout.filesHeight(staged: staged.count)
        case .playing:
            // The player and its lyrics need less room than the lists do.
            return musicBrowserOpen || musicQueueOpen
                ? NotchLayout.agentsSize.height : NotchLayout.playingHeight
        case .home, .notes: return NotchLayout.agentsSize.height
        }
    }

    var selectedSession: AgentSession? {
        sessions.first { $0.id == selectedSessionID }
    }

    /// Player controls stay silent on the trackpad: haptics there felt noisy.
    func perform(_ command: MediaCommand) {
        onCommand(command)
    }

    func openMusicBrowser() {
        musicQuery = ""
        musicBrowserOpen = true
        onMusicQuery()
    }

    func select(_ newTab: AgentsTab) {
        tab = newTab
        musicBrowserOpen = false
        musicQueueOpen = false
    }

    /// Opens a session's conversation; from the office this jumps to the sessions tab.
    func open(_ session: AgentSession, fromOffice: Bool = false) {
        switch session.kind {
        case .code:
            selectedSessionID = session.id
            if fromOffice { tab = .sessions }
        case .chat:
            onOpenChat(session)
        }
    }

    func openNewSession() {
        tab = .sessions
        selectedSessionID = nil
        newSessionError = nil
        newSessionOpen = true
        Task {
            let projects = await Task.detached(priority: .utility) {
                NewSession.recentProjects(in: GamutPaths.claudeProjects)
            }.value
            recentProjects = projects
            let t3Enabled = settings.showT3
            let installed = await Task.detached(priority: .utility) {
                SessionLauncher.installedAgents(t3Enabled: t3Enabled)
            }.value
            // Gamut is built around Claude Code, so it stays when nothing at all is found.
            availableAgents = installed.isEmpty ? [.claude] : installed
            if !availableAgents.contains(newSessionAgent), let first = availableAgents.first {
                newSessionAgent = first
            }
            t3Projects =
                settings.showT3
                ? await Task.detached(priority: .utility) { T3CLI.projectRoots() }.value : []
            pickFolderForAgent()
        }
    }

    func chooseNewSessionAgent(_ agent: NewSession.Agent) {
        newSessionAgent = agent
        newSessionError = nil
        pickFolderForAgent()
    }

    /// Keeps the chosen folder only when the agent can start there.
    private func pickFolderForAgent() {
        if let chosen = newSessionDirectory, newSessionAgent != .t3 || t3Projects.contains(chosen) {
            return
        }
        newSessionDirectory = newSessionFolders.first
    }

    func openChatReply(_ session: AgentSession) {
        guard session.kind == .chat, !settings.privacyMode else { return }
        selectedSessionID = session.id
    }

    func startNewSession() {
        guard let directory = newSessionDirectory else { return }
        let prompt = AgentReply.normalizedPrompt(newSessionPrompt)
        if newSessionAgent.needsPrompt && prompt == nil { return }
        onStartSession(newSessionAgent, directory, prompt)
    }

    func dismiss(_ session: AgentSession) {
        dismissals.dismiss(session)
        if selectedSessionID == session.id { selectedSessionID = nil }
        refreshSessions()
    }

    private func refreshSessions() {
        let chats = settings.showClaudeChats ? chatSessions : []
        let t3 = settings.showT3 ? t3Sessions : []
        let visible = dismissals.visible(chats + codeSessions + t3)
        if visible != sessions { sessions = visible }
        let now = Date()
        attention.update(visible, now: now)
        if agentsOpen { attention.acknowledge(now: now, includeReminders: false) }
        if let until = attention.doneUntil, until > now {
            // Re-evaluate once the checkmark has had its moment.
            DispatchQueue.main.asyncAfter(deadline: .now() + until.timeIntervalSince(now) + 0.05) {
                [weak self] in
                self?.updateMode()
            }
        }
        updateMode()
    }

    /// Clicking the pulsing island opens the panel on the agent that asked.
    func answerAttention() {
        if case .needsYou(let session) = signal {
            tab = .sessions
            selectedSessionID = session.id
        }
        agentsOpen = true
    }

    /// The permission request the island can answer right now.
    var permissionRequest: (session: AgentSession, prompt: PermissionPrompt)? {
        guard case .needsYou(let session) = signal, let prompt = session.permission else {
            return nil
        }
        return (session, prompt)
    }

    func answerPermission(_ decision: PermissionDecision, for session: AgentSession) {
        guard let id = session.permission?.requestID else { return }
        onPermission(session.id, id, decision)
    }

    func handlePanelKey(_ key: PanelKey, repeating: Bool) -> Bool {
        guard !settings.privacyMode else { return false }
        let approval: AgentSession? =
            mode == .permission
            ? permissionRequest?.session
            : agentsOpen && tab == .sessions ? selectedSession : nil
        if let approval, approval.permission?.requestID != nil,
            let decision = key.permissionDecision
        {
            if !repeating { answerPermission(decision, for: approval) }
            return true
        }
        guard agentsOpen, tab == .sessions, selectedSessionID == nil, !newSessionOpen else {
            return false
        }
        let order = SessionGroups(sessions.filter(sessionFilter.matches)).listOrder(
            collapsed: collapsedProjects)
        if let id = key.move(in: order.map(\.id), from: keyboardSessionID) {
            keyboardSessionID = id
            return true
        }
        if key == .enter || key == .keypadEnter,
            let session = order.first(where: { $0.id == keyboardSessionID })
        {
            if !repeating { open(session) }
            return true
        }
        return false
    }

    private func updateMode() {
        let track = settings.showMusic ? nowPlaying : nil
        let now = Date()
        attention.remindAfter =
            settings.waitReminderSeconds > 0 ? Double(settings.waitReminderSeconds) : nil
        scheduleReminder(
            !agentsOpen && settings.alertWhenNeeded && !settings.privacyMode
                ? attention.nextReminder(after: now) : nil)
        var current = attention.signal(at: now, hideAgentContent: settings.privacyMode)
        switch current {
        case .needsYou where !settings.alertWhenNeeded, .done where !settings.flashWhenDone:
            current = nil
        default:
            break
        }
        if current != signal { signal = current }
        let next = NotchMode.resolve(
            current: mode,
            isPlaying: track?.isPlaying ?? false,
            hasTrack: track != nil,
            isHovering: isHovering,
            agentsOpen: agentsOpen,
            signal: current,
            showStatus: settings.alwaysShowStatus && agentsActive,
            dictating: dictating && settings.showDictation
        )
        onWaveformActivity(next == .compact && settings.liveWaveform)
        let resting = NotchMode.resolve(
            current: .hidden, isPlaying: track?.isPlaying ?? false, hasTrack: track != nil,
            isHovering: false, agentsOpen: false, signal: current,
            showStatus: settings.alwaysShowStatus && agentsActive,
            dictating: dictating && settings.showDictation)
        if resting != restingMode { restingMode = resting }
        guard next != mode else { return }
        if settings.haptics, let cue = HapticCue.forTransition(from: mode, to: next) {
            onHaptic(cue)
        }
        mode = next
        onModeChange(next)
    }

    private func scheduleReminder(_ date: Date?) {
        guard reminderTimer?.fireDate != date else { return }
        reminderTimer?.invalidate()
        reminderTimer = nil
        guard let date else { return }
        let timer = Timer(fire: date, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.reminderTimer = nil
                self?.updateMode()
            }
        }
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        reminderTimer = timer
    }
}

/// Sizes of the black island in each mode.
enum NotchLayout {
    static let expandedSize = CGSize(width: 440, height: 128)
    static let agentsSize = CGSize(width: 800, height: 340)
    /// The Playing page: artwork, controls and a handful of lyric lines.
    static let playingHeight: CGFloat = 272
    static let permissionSize = CGSize(width: 440, height: 96)
    /// The dictating island is a notch band; the words open it downward.
    static let dictatingEar: CGFloat = 58
    static let dictatingTextWidth: CGFloat = 440
    static let dictatingStatusWidth: CGFloat = 280
    static let lineHeight: CGFloat = 16
    /// The resting island carries three counts and a percentage, so its ears are wider.

    /// Extra height of the expanded player for the lyrics line.
    static let lyricsHeight: CGFloat = 24

    static func size(
        for mode: NotchMode, geometry: NotchGeometry, lyrics: Bool = false,
        statusEar: CGFloat = StatusLayout.minEar, statusPill: CGFloat? = nil,
        compactExtra: CGFloat = 0, compactPill: CGFloat? = nil,
        dictationRows: Int = 0, agentsBody: CGFloat = agentsSize.height
    ) -> CGSize {
        let notch = geometry.notch.size
        switch mode {
        case .hidden: return notch
        case .compact:
            let width =
                geometry.hasHardwareNotch
                ? geometry.panel.size.width + compactExtra * 2
                : (compactPill ?? 96)
            return CGSize(width: width, height: geometry.panel.size.height)
        case .status:
            let width =
                geometry.hasHardwareNotch
                ? notch.width + statusEar * 2
                : (statusPill ?? statusEar * 2)
            return CGSize(width: width, height: notch.height)
        case .expanded:
            return CGSize(
                width: expandedSize.width,
                height: notch.height + expandedSize.height + (lyrics ? lyricsHeight : 0))
        case .agents:
            return CGSize(width: agentsSize.width, height: notch.height + agentsBody)
        case .permission:
            return CGSize(
                width: permissionSize.width, height: notch.height + permissionSize.height)
        case .dictating:
            if dictationRows == 0 {
                let width =
                    geometry.hasHardwareNotch
                    ? notch.width + dictatingEar * 2
                    : dictatingEar * 2
                return CGSize(width: width, height: notch.height)
            }
            if dictationRows < 0 {
                return CGSize(width: dictatingStatusWidth, height: notch.height + 40)
            }
            return CGSize(
                width: dictatingTextWidth,
                height: notch.height + 20 + CGFloat(dictationRows) * lineHeight)
        }
    }

    static func bottomRadius(for mode: NotchMode, dictationRows: Int = 0) -> CGFloat {
        switch mode {
        case .hidden, .compact, .status: 14
        // The dictating island starts as a notch band, so it starts with a notch's corners.
        case .dictating: dictationRows == 0 ? 14 : dictationRows < 0 ? 22 : 26
        case .expanded, .permission: 34
        case .agents: 38
        }
    }

    /// Room for the largest mode; the window itself never resizes, only its content.
    static func panelFrame(for geometry: NotchGeometry) -> CGRect {
        let largest = size(
            for: .agents, geometry: geometry,
            agentsBody: max(agentsSize.height, AgentsLayout.maxHeight))
        let width = largest.width + 40
        let height = largest.height + 20
        return CGRect(
            x: geometry.notch.midX - width / 2, y: geometry.notch.maxY - height,
            width: width, height: height)
    }

    /// Visible island in screen coordinates.
    static func visibleRect(
        for mode: NotchMode, geometry: NotchGeometry, lyrics: Bool = false,
        statusEar: CGFloat = StatusLayout.minEar, statusPill: CGFloat? = nil,
        compactExtra: CGFloat = 0, compactPill: CGFloat? = nil,
        dictationRows: Int = 0, agentsBody: CGFloat = agentsSize.height
    ) -> CGRect {
        let size = size(
            for: mode, geometry: geometry, lyrics: lyrics, statusEar: statusEar,
            statusPill: statusPill, compactExtra: compactExtra, compactPill: compactPill,
            dictationRows: dictationRows, agentsBody: agentsBody)
        return CGRect(
            x: geometry.notch.midX - size.width / 2, y: geometry.notch.maxY - size.height,
            width: size.width, height: size.height)
    }
}
