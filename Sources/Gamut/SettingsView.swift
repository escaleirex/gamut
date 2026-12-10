import GamutCore
import ServiceManagement
import SwiftUI

/// Settings with the sections on the left and the chosen page on the right.
struct SettingsView: View {
    enum Page: String, CaseIterable, Identifiable {
        case general = "General"
        case dictation = "Dictation"
        case island = "Island"
        case music = "Music"
        case agents = "Agents"
        case integrations = "Integrations"

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .dictation: "mic"
            case .island: "menubar.rectangle"
            case .music: "music.note"
            case .agents: "sparkles"
            case .integrations: "link"
            }
        }
    }

    @Bindable var model: NotchModel
    @State private var page: Page

    init(model: NotchModel, page: Page = .general) {
        self.model = model
        _page = State(initialValue: page)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            detail
        }
        .frame(minWidth: 700, minHeight: 480)
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in
            model.refreshLaunchAtLogin()
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Page.allCases) { item in
                Button {
                    page = item
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: item.symbol).font(.system(size: 13)).frame(width: 20)
                        Text(item.rawValue)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7)
                            .fill(page == item ? Color.accentColor.opacity(0.9) : .clear)
                    )
                    .foregroundStyle(page == item ? Color.white : Color.primary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.notch)
            }
            Spacer()
            Button("Quit Gamut") { NSApp.terminate(nil) }
                .controlSize(.small)
                .padding(.horizontal, 10)
        }
        .padding(10)
        .frame(width: 190)
        .background(.background.secondary)
    }

    @ViewBuilder private var detail: some View {
        Form {
            switch page {
            case .general: general
            case .dictation: DictationSettingsSection(model: model)
            case .island: island
            case .music: music
            case .agents: agents
            case .integrations: integrations
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Pages

    @ViewBuilder private var general: some View {
        Section("Startup") {
            Toggle(
                "Launch at login",
                isOn: Binding(
                    get: { model.launchAtLogin.isRequested },
                    set: { model.setLaunchAtLogin($0) })
            )
            .disabled(model.launchAtLogin == .unavailable)
            if model.launchAtLogin == .unavailable {
                Text("Open Gamut.app to manage launch at login.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if model.launchAtLogin == .needsApproval {
                Text("Allow Gamut in Login Items to finish enabling launch at login.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Open Login Items", action: SMAppService.openSystemSettingsLoginItems)
            }
            if let error = model.launchAtLoginError {
                Text(error).font(.caption).foregroundStyle(.red)
            }
        }
        Section("Updates") {
            Toggle(isOn: $model.settings.autoUpdate) {
                Text("Update automatically")
                Text("Installs new releases from GitHub while the island is idle, then reopens.")
            }
            if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
                as? String
            {
                LabeledContent("Version", value: version)
                    .help(releaseNotes(version))
            }
            Button("Check for updates", action: model.onCheckForUpdates)
                .help(releaseNotes(model.latestVersion))
            if let status = model.updateStatus {
                Text(status).font(.caption).foregroundStyle(.secondary)
            }
        }
        Section("Privacy") {
            Toggle(isOn: $model.settings.privacyMode) {
                Text("Hide agent details")
                Text("Turn on before sharing your screen to hide agent activity and alerts.")
            }
            Toggle(isOn: $model.settings.keepClipboardHistory) {
                Text("Remember what I copy")
                Text(
                    "Fills the Clipboard page. Kept in memory only, never on disk; passwords from password managers are skipped."
                )
            }
        }
    }

    private var displaysSummary: String {
        switch (model.settings.islandDisplays.builtIn, model.settings.islandDisplays.external) {
        case (true, true): "All displays"
        case (false, true): "External displays"
        default: "MacBook display"
        }
    }

    /// One of the two choices; the last one left can't be turned off.
    private func display(
        _ key: WritableKeyPath<IslandDisplays, Bool>, other: KeyPath<IslandDisplays, Bool>
    ) -> Binding<Bool> {
        Binding(
            get: { model.settings.islandDisplays[keyPath: key] },
            set: { on in
                guard on || model.settings.islandDisplays[keyPath: other] else { return }
                model.settings.islandDisplays[keyPath: key] = on
            })
    }

    @ViewBuilder private var island: some View {
        Section("Resting island") {
            Toggle("Keep agent counts on the island", isOn: $model.settings.alwaysShowStatus)
            Picker("Account in the island's ring", selection: $model.settings.statusAccount) {
                Text("Automatic").tag("")
                ForEach(
                    model.providerInstances.values.filter { $0.driver == "claudeAgent" }
                        .sorted { $0.id < $1.id }, id: \.id
                ) { Text($0.name).tag($0.id) }
            }
            .disabled(!model.settings.alwaysShowStatus)
            Toggle(
                "Trackpad haptics when the island opens and closes",
                isOn: $model.settings.haptics)
        }
        Section("Displays") {
            LabeledContent("Show the island on") {
                Menu(displaysSummary) {
                    Toggle("MacBook display", isOn: display(\.builtIn, other: \.external))
                    Toggle("External displays", isOn: display(\.external, other: \.builtIn))
                }
                .fixedSize()
            }
            Text(
                "With both, the island shows on every display; only the one the pointer is on opens. A Mac without a built-in display always uses its external ones."
            )
            .font(.caption).foregroundStyle(.secondary)
        }
        Section("Opening the agents panel") {
            Picker("Shortcut", selection: $model.settings.shortcut) {
                Text("Double-tap ⌘").tag(GamutSettings.Shortcut.doubleCommand)
                Text("Double-tap ⌥").tag(GamutSettings.Shortcut.doubleOption)
                Text("Double-tap ⌃").tag(GamutSettings.Shortcut.doubleControl)
                Text("Custom combination").tag(GamutSettings.Shortcut.custom)
            }
            if model.settings.shortcut == .custom {
                LabeledContent("Combination") {
                    KeyRecorder(
                        model: model,
                        key: Binding(
                            get: {
                                model.settings.customShortcut
                                    ?? DictationKey(
                                        keyCode: 0, modifierOnly: false, modifiers: 0,
                                        name: "Click to record")
                            },
                            set: { model.settings.customShortcut = $0 }))
                }
                Text(KeyRecorder.hint).font(.caption).foregroundStyle(.secondary)
            }
            Toggle(
                "Open it when hovering the island", isOn: $model.settings.openAgentsOnHover)
        }
        Section("Alerts") {
            Toggle(
                "Blink when an agent needs permission or an answer",
                isOn: $model.settings.alertWhenNeeded)
            Picker(
                "Remind me about waiting agents", selection: $model.settings.waitReminderSeconds
            ) {
                Text("Off").tag(0)
                ForEach([15, 30, 60, 120], id: \.self) { seconds in
                    Text("\(seconds) seconds").tag(seconds)
                }
            }
            .disabled(!model.settings.alertWhenNeeded)
            Toggle("Flash a checkmark when a task finishes", isOn: $model.settings.flashWhenDone)
            Toggle(
                "Show \"Listening\" while OpenWhispr is dictating",
                isOn: $model.settings.showDictation
            )
            .disabled(model.settings.localDictation)
        }
    }

    @ViewBuilder private var music: some View {
        Section("Players") {
            Toggle("Show music while it plays", isOn: $model.settings.showMusic)
            Toggle(isOn: $model.settings.showExtraPlayers) {
                Text("Show playback from browsers and QuickTime")
                Text("Safari and Chrome require Allow JavaScript from Apple Events.")
            }
            .disabled(!model.settings.showMusic)
            Picker("Music service", selection: $model.settings.musicProvider) {
                ForEach(MusicSource.allCases) { Text($0.name).tag($0) }
            }
            Text(
                "What the Playing page's search, recents and queue work with. Spotify can play a pasted link and open its own search; it has no queue or recents for other apps."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            SecureField("Cider API token", text: $model.settings.ciderToken)
                .disabled(!model.settings.showMusic)
            Text(
                "Cider has no AppleScript. Create a token in Cider → Settings → Connectivity → Manage External Application Access."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Section("Player") {
            if #available(macOS 14.2, *) {
                Toggle(isOn: $model.settings.liveWaveform) {
                    Text("Use real audio for the waveform")
                    Text("Uses system audio levels while the compact player is visible.")
                }
                .disabled(!model.settings.showMusic)
            }
            Toggle(isOn: $model.settings.animatedCovers) {
                Text("Animated album covers")
                Text("Apple Music's motion artwork, when Cider plays an album that has one.")
            }
            Toggle(isOn: $model.settings.showLyrics) {
                Text("Show synced lyrics in the expanded player")
                Text("Looks up the playing track's title and artist on lrclib.net.")
            }
        }
    }

    @ViewBuilder private var agents: some View {
        Section("Sessions") {
            Toggle(
                "Reply to idle Claude Code sessions from the panel",
                isOn: $model.settings.replyFromPanel)
            Toggle(isOn: $model.settings.answerPermissions) {
                Text("Allow or deny permission requests from the island")
                Text(
                    "Hover the warning to answer. Without an answer the terminal asks after a minute."
                )
            }
            Picker(
                "Drop silent coding sessions after",
                selection: $model.settings.staleAgentMinutes
            ) {
                ForEach([15, 30, 60, 180], id: \.self) { minutes in
                    Text(minutes < 60 ? "\(minutes) minutes" : "\(minutes / 60) h").tag(minutes)
                }
            }
        }
        Section("Claude app chats") {
            Toggle(isOn: $model.settings.showClaudeChats) {
                Text("Show chats from the Claude app")
                Text(
                    "Uses extra battery: Gamut reads the Claude app's window, and the app keeps more work going while it's read."
                )
            }
            Toggle("Pause chat tracking on battery", isOn: $model.settings.pauseChatsOnBattery)
                .disabled(!model.settings.showClaudeChats)
            Picker("Keep chats listed for", selection: $model.settings.chatRetentionMinutes) {
                ForEach([5, 15, 30, 60], id: \.self) { Text("\($0) minutes").tag($0) }
            }
            .disabled(!model.settings.showClaudeChats)
        }
    }

    @ViewBuilder private var integrations: some View {
        Section("T3 Code") {
            Toggle(isOn: $model.settings.showT3) {
                Text("Show T3 Code threads")
                Text("Read through the t3 command while T3 Code runs; no hooks needed.")
            }
            LabeledContent("Chat controls") {
                Text(model.t3Connected ? "Connected" : "Not connected")
                    .foregroundStyle(.secondary)
            }
        }
        Section("Agent hooks") {
            ForEach(AgentProvider.hooked, id: \.self) { provider in
                LabeledContent(provider.name) {
                    HStack {
                        let installed = model.installedHooks.contains(provider)
                        Text(installed ? "Installed" : "Not installed")
                            .foregroundStyle(.secondary)
                        if installed {
                            Button("Remove") { model.onRemoveHooks(provider) }
                        } else {
                            Button("Install") { model.onInstallHooks(provider) }
                        }
                    }
                }
            }
            if model.installedHooks.contains(.codex) {
                Text("Trust Gamut’s hooks in Codex Settings → Hooks or /hooks in the CLI.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

extension SettingsView {
    /// A release's notes for a tooltip; the changelog bullets are long, so it stops at a page.
    fileprivate func releaseNotes(_ version: String?) -> String {
        guard let version, let notes = model.releaseNotes[version], !notes.isEmpty else {
            return "Release notes load from GitHub."
        }
        return "Gamut \(version)\n\n" + String(notes.prefix(1200))
    }
}
