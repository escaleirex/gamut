import Foundation

/// User preferences, stored as JSON in UserDefaults.
public struct GamutSettings: Codable, Equatable, Sendable {
    public enum RewriteMode: String, Codable, CaseIterable, Sendable {
        case off, always, hotkey
    }

    public enum Shortcut: String, Codable, CaseIterable, Sendable {
        case doubleCommand
        case doubleOption
        case doubleControl
        /// Any key combination, recorded in the settings (`customShortcut`).
        case custom
    }

    public enum CharacterStyle: String, Codable, CaseIterable, Sendable {
        /// The Claude Code mascot, one accessory per agent.
        case clawd
        case people
    }

    public var showMusic = true
    public var showExtraPlayers = false
    public var liveWaveform = false
    public var showClaudeChats = true
    public var privacyMode = false
    /// How long a Claude app chat stays listed after it was last open.
    public var chatRetentionMinutes = 15
    public var shortcut: Shortcut = .doubleCommand
    public var customShortcut: DictationKey?
    public var haptics = true
    /// Code agents that stay quiet this long leave the office without a SessionEnd.
    public var staleAgentMinutes = 60
    /// Lets the conversation view send prompts to idle Claude Code sessions.
    public var replyFromPanel = true
    public var characters: CharacterStyle = .clawd
    /// Stops reading the Claude app on battery unless the agents panel is open.
    public var pauseChatsOnBattery = true
    /// Pulse the island while a Claude Code agent waits for permission or an answer.
    public var alertWhenNeeded = true
    /// The delay before a looked-at request pulses once more, or zero to disable reminders.
    public var waitReminderSeconds = 30
    /// Flash a checkmark when a task finishes.
    public var flashWhenDone = true
    /// Let Claude Code permission requests be allowed or denied from the island.
    public var answerPermissions = true
    /// Fetch synced lyrics from lrclib.net for the expanded player.
    public var showLyrics = true
    /// Play Apple Music's motion artwork in place of the still cover, when there is one.
    public var animatedCovers = true
    /// List T3 Code threads next to the other agents.
    public var showT3 = true
    /// Keep the agent counts on the notch ears when nothing else is going on.
    public var alwaysShowStatus = true
    /// The account whose 5-hour limit the resting island rings; empty picks one on its own.
    public var statusAccount = ""
    /// Open the agents panel after hovering the island for a moment, not only with ⌘⌘.
    public var openAgentsOnHover = true
    /// Open the island downward while OpenWhispr is recording.
    public var showDictation = true
    /// Dictate with Gamut itself (hold Right ⌘), instead of leaving it to OpenWhispr.
    public var localDictation = false
    /// Tidy the dictated text with a small local model before it is typed.
    public var cleanupDictation = true
    /// Seconds without dictation before the speech and cleanup servers are stopped to free
    /// their memory (about 1.3 GB). The next dictation starts them again.
    public var engineIdleSeconds = 120
    public var pauseMediaWhileDictating = true
    /// How long the dictation key must be held before recording starts, so a quick press
    /// (a shortcut, a special character) never pauses the music or opens the island.
    public var dictationDelay = 0.25
    /// The input device dictation records from, by Core Audio UID. Empty follows the system.
    public var microphoneID = ""
    public var dictationKey = DictationKey.rightCommand
    /// Whether the dictated text is also rewritten to say what was meant (like Google's Rambler):
    /// never, every time (instead of the plain cleanup), or only with its own key.
    public var rewriteMode = RewriteMode.off
    public var rewriteKey = DictationKey.rightOption
    /// Names and terms the speaker uses, which recognition tends to hear as everyday words.
    public var dictationVocabulary = "Claude, Sonnet, Opus, Haiku, Anthropic"
    public var speechModel = SpeechModel.defaultID
    public var cleanupModel = CleanupModel.defaultID
    /// Cider's external-app token (Cider → Settings → Connectivity). Empty turns Cider off.
    public var ciderToken = ""
    /// The service the music browser and the queue work with.
    public var musicProvider = MusicSource.cider
    /// The clipboard page remembers what was copied, in memory only.
    public var keepClipboardHistory = true
    /// Install new releases from GitHub on its own, while the island is idle.
    public var autoUpdate = true
    /// The displays the island may appear on.
    public var islandDisplays = IslandDisplays()
    /// The home page's cards, in order.
    public var homeLayout = HomeLayout.standard
    /// The calendar card lists today's events instead of showing the month.
    public var calendarShowsToday = false

    public init() {}

    /// Missing keys fall back to defaults, so adding a setting never resets the others.
    public init(from decoder: Decoder) throws {
        let defaults = GamutSettings()
        let container = try decoder.container(keyedBy: CodingKeys.self)
        showMusic =
            try container.decodeIfPresent(Bool.self, forKey: .showMusic) ?? defaults.showMusic
        showExtraPlayers =
            try container.decodeIfPresent(Bool.self, forKey: .showExtraPlayers)
            ?? defaults.showExtraPlayers
        liveWaveform =
            try container.decodeIfPresent(Bool.self, forKey: .liveWaveform) ?? defaults.liveWaveform
        showClaudeChats =
            try container.decodeIfPresent(Bool.self, forKey: .showClaudeChats)
            ?? defaults.showClaudeChats
        privacyMode =
            try container.decodeIfPresent(Bool.self, forKey: .privacyMode) ?? defaults.privacyMode
        chatRetentionMinutes =
            try container.decodeIfPresent(Int.self, forKey: .chatRetentionMinutes)
            ?? defaults.chatRetentionMinutes
        shortcut =
            (try? container.decodeIfPresent(Shortcut.self, forKey: .shortcut)) ?? defaults.shortcut
        customShortcut = try? container.decodeIfPresent(DictationKey.self, forKey: .customShortcut)
        haptics = try container.decodeIfPresent(Bool.self, forKey: .haptics) ?? defaults.haptics
        staleAgentMinutes =
            try container.decodeIfPresent(Int.self, forKey: .staleAgentMinutes)
            ?? defaults.staleAgentMinutes
        replyFromPanel =
            try container.decodeIfPresent(Bool.self, forKey: .replyFromPanel)
            ?? defaults.replyFromPanel
        characters =
            (try? container.decodeIfPresent(CharacterStyle.self, forKey: .characters))
            ?? defaults.characters
        pauseChatsOnBattery =
            try container.decodeIfPresent(Bool.self, forKey: .pauseChatsOnBattery)
            ?? defaults.pauseChatsOnBattery
        alertWhenNeeded =
            try container.decodeIfPresent(Bool.self, forKey: .alertWhenNeeded)
            ?? defaults.alertWhenNeeded
        waitReminderSeconds =
            try container.decodeIfPresent(Int.self, forKey: .waitReminderSeconds)
            ?? defaults.waitReminderSeconds
        flashWhenDone =
            try container.decodeIfPresent(Bool.self, forKey: .flashWhenDone)
            ?? defaults.flashWhenDone
        answerPermissions =
            try container.decodeIfPresent(Bool.self, forKey: .answerPermissions)
            ?? defaults.answerPermissions
        animatedCovers =
            try container.decodeIfPresent(Bool.self, forKey: .animatedCovers)
            ?? defaults.animatedCovers
        showLyrics =
            try container.decodeIfPresent(Bool.self, forKey: .showLyrics) ?? defaults.showLyrics
        showT3 = try container.decodeIfPresent(Bool.self, forKey: .showT3) ?? defaults.showT3
        statusAccount =
            try container.decodeIfPresent(String.self, forKey: .statusAccount)
            ?? defaults.statusAccount
        alwaysShowStatus =
            try container.decodeIfPresent(Bool.self, forKey: .alwaysShowStatus)
            ?? defaults.alwaysShowStatus
        openAgentsOnHover =
            try container.decodeIfPresent(Bool.self, forKey: .openAgentsOnHover)
            ?? defaults.openAgentsOnHover
        showDictation =
            try container.decodeIfPresent(Bool.self, forKey: .showDictation)
            ?? defaults.showDictation
        localDictation =
            try container.decodeIfPresent(Bool.self, forKey: .localDictation)
            ?? defaults.localDictation
        pauseMediaWhileDictating =
            try container.decodeIfPresent(Bool.self, forKey: .pauseMediaWhileDictating)
            ?? defaults.pauseMediaWhileDictating
        dictationDelay =
            try container.decodeIfPresent(Double.self, forKey: .dictationDelay)
            ?? defaults.dictationDelay
        microphoneID =
            try container.decodeIfPresent(String.self, forKey: .microphoneID)
            ?? defaults.microphoneID
        cleanupDictation =
            try container.decodeIfPresent(Bool.self, forKey: .cleanupDictation)
            ?? defaults.cleanupDictation
        engineIdleSeconds =
            try container.decodeIfPresent(Int.self, forKey: .engineIdleSeconds)
            ?? defaults.engineIdleSeconds
        dictationKey =
            (try? container.decodeIfPresent(DictationKey.self, forKey: .dictationKey))
            ?? defaults.dictationKey
        rewriteMode =
            (try? container.decodeIfPresent(RewriteMode.self, forKey: .rewriteMode))
            ?? defaults.rewriteMode
        rewriteKey =
            (try? container.decodeIfPresent(DictationKey.self, forKey: .rewriteKey))
            ?? defaults.rewriteKey
        dictationVocabulary =
            try container.decodeIfPresent(String.self, forKey: .dictationVocabulary)
            ?? defaults.dictationVocabulary
        speechModel =
            try container.decodeIfPresent(String.self, forKey: .speechModel)
            ?? defaults.speechModel
        cleanupModel =
            try container.decodeIfPresent(String.self, forKey: .cleanupModel)
            ?? defaults.cleanupModel
        ciderToken =
            try container.decodeIfPresent(String.self, forKey: .ciderToken) ?? defaults.ciderToken
        musicProvider =
            try container.decodeIfPresent(MusicSource.self, forKey: .musicProvider)
            ?? defaults.musicProvider
        keepClipboardHistory =
            try container.decodeIfPresent(Bool.self, forKey: .keepClipboardHistory)
            ?? defaults.keepClipboardHistory
        autoUpdate =
            try container.decodeIfPresent(Bool.self, forKey: .autoUpdate) ?? defaults.autoUpdate
        islandDisplays =
            try container.decodeIfPresent(IslandDisplays.self, forKey: .islandDisplays)
            ?? defaults.islandDisplays
        homeLayout =
            try container.decodeIfPresent([HomeTile].self, forKey: .homeLayout)
            ?? defaults.homeLayout
        calendarShowsToday =
            try container.decodeIfPresent(Bool.self, forKey: .calendarShowsToday)
            ?? defaults.calendarShowsToday
    }

    public static func load(from defaults: UserDefaults, key: String = "settings")
        -> GamutSettings
    {
        guard let data = defaults.data(forKey: key),
            let settings = try? JSONDecoder().decode(GamutSettings.self, from: data)
        else { return GamutSettings() }
        return settings
    }

    public func save(to defaults: UserDefaults, key: String = "settings") throws {
        defaults.set(try JSONEncoder().encode(self), forKey: key)
    }
}

/// Which displays the island sits on. With both, it sits on every display at once; only the one
/// the pointer is on reacts.
public struct IslandDisplays: Codable, Equatable, Sendable {
    public var builtIn = true
    public var external = false

    public init(builtIn: Bool = true, external: Bool = false) {
        self.builtIn = builtIn
        self.external = external
    }

    /// The screens (indices into `isBuiltIn`) that get an island. With none allowed connected
    /// (lid closed, MacBook only), every connected screen does.
    public func allowed(isBuiltIn: [Bool]) -> [Int] {
        let allowed = isBuiltIn.indices.filter { isBuiltIn[$0] ? builtIn : external }
        return allowed.isEmpty ? Array(isBuiltIn.indices) : allowed
    }

    /// The allowed screen that reacts to the pointer: the pointer's, else the one that did, else
    /// the first.
    public func screen(isBuiltIn: [Bool], pointer: Int?, current: Int?) -> Int? {
        let allowed = allowed(isBuiltIn: isBuiltIn)
        if let pointer, allowed.contains(pointer) { return pointer }
        if let current, allowed.contains(current) { return current }
        return allowed.first
    }
}
