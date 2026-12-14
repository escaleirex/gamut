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
    @Environment(\.stillRender) private var still

    init(model: NotchModel, page: Page = .general) {
        self.model = model
        _page = State(initialValue: page)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            detail
        }
        .frame(minWidth: 700, minHeight: 480)
        .foregroundStyle(.white)
        .background { SettingsBackground(still: still) }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in
            model.refreshLaunchAtLogin()
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Page.allCases) { item in
                SettingsSidebarItem(
                    title: item.rawValue, symbol: item.symbol, selected: page == item
                ) { page = item }
            }
            Spacer()
            Button("Quit Gamut") { NSApp.terminate(nil) }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.62))
                .padding(.horizontal, 10).padding(.vertical, 6)
        }
        // The top padding clears the traffic lights.
        .padding(.horizontal, 10).padding(.bottom, 12).padding(.top, 50)
        .frame(width: 188)
        .frame(maxHeight: .infinity)
        .glassSurface(Rectangle(), fallback: 0.06)
    }

    private var detail: some View {
        PageScroll(still: still) {
            VStack(alignment: .leading, spacing: 14) {
                Text(page.rawValue)
                    .font(.system(size: 22, weight: .semibold))
                    .padding(.bottom, 2)
                    .accessibilityAddTraits(.isHeader)
                switch page {
                case .general: general
                case .dictation: DictationSettingsSection(model: model)
                case .island: island
                case .music: music
                case .agents: agents
                case .integrations: integrations
                }
            }
            .padding(.top, 30).padding(.bottom, 24).padding(.horizontal, 22)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    // MARK: Pages

    @ViewBuilder private var general: some View {
        SettingsCard(title: "Startup") {
            SettingToggle(
                title: "Launch at login",
                isOn: Binding(
                    get: { model.launchAtLogin.isRequested },
                    set: { model.setLaunchAtLogin($0) })
            )
            .disabled(model.launchAtLogin == .unavailable)
            if model.launchAtLogin == .unavailable {
                SettingNote("Open Gamut.app to change this.")
            }
            if model.launchAtLogin == .needsApproval {
                SettingNote("Allow Gamut in Login Items to finish.")
                Button("Open Login Items", action: SMAppService.openSystemSettingsLoginItems)
            }
            if let error = model.launchAtLoginError {
                Text(error).font(.system(size: 11.5)).foregroundStyle(.red)
            }
        }
        SettingsCard(title: "Updates") {
            SettingToggle(
                title: "Update automatically",
                detail: "Installs releases while the island is idle.",
                isOn: $model.settings.autoUpdate)
            if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
                as? String
            {
                SettingRow(title: "Version") { Text(version).foregroundStyle(.white.opacity(0.62)) }
                    .help(releaseNotes(version))
            }
            HStack {
                Button("Check for updates", action: model.onCheckForUpdates)
                    .help(releaseNotes(model.latestVersion))
                if let status = model.updateStatus { SettingNote(status) }
            }
        }
        SettingsCard(title: "Privacy") {
            SettingToggle(
                title: "Hide agent details",
                detail: "Turn on before sharing your screen.",
                isOn: $model.settings.privacyMode)
            SettingToggle(
                title: "Remember what I copy",
                detail:
                    "Memory only, never on disk. Passwords are skipped.",
                isOn: $model.settings.keepClipboardHistory)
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
        SettingsCard(title: "Resting island") {
            SettingToggle(
                title: "Keep agent counts on the island", isOn: $model.settings.alwaysShowStatus)
            SettingRow(title: "Account in the island's ring") {
                Picker("Account in the island's ring", selection: $model.settings.statusAccount) {
                    Text("Automatic").tag("")
                    ForEach(
                        model.providerInstances.values.filter {
                            $0.enabled
                                && ["claudeAgent", "codex", "antigravity"].contains($0.driver)
                        }
                        .sorted { $0.id < $1.id }, id: \.id
                    ) { Text($0.name).tag($0.id) }
                }
                .labelsHidden()
            }
            .disabled(!model.settings.alwaysShowStatus)
            SettingToggle(
                title: "Trackpad haptics when the island opens and closes",
                isOn: $model.settings.haptics)
        }
        SettingsCard(title: "Displays") {
            SettingRow(title: "Show the island on") {
                Menu(displaysSummary) {
                    Toggle("MacBook display", isOn: display(\.builtIn, other: \.external))
                    Toggle("External displays", isOn: display(\.external, other: \.builtIn))
                }
            }
            SettingNote("With both, it shows on every display; only the pointer's opens.")
        }
        SettingsCard(title: "Opening the agents panel") {
            SettingRow(title: "Shortcut") {
                Picker("Shortcut", selection: $model.settings.shortcut) {
                    Text("Double-tap ⌘").tag(GamutSettings.Shortcut.doubleCommand)
                    Text("Double-tap ⌥").tag(GamutSettings.Shortcut.doubleOption)
                    Text("Double-tap ⌃").tag(GamutSettings.Shortcut.doubleControl)
                    Text("Custom combination").tag(GamutSettings.Shortcut.custom)
                }
                .labelsHidden()
            }
            if model.settings.shortcut == .custom {
                SettingRow(title: "Combination") {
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
                SettingNote(KeyRecorder.hint)
            }
            SettingToggle(
                title: "Open it when hovering the island", isOn: $model.settings.openAgentsOnHover)
        }
        SettingsCard(title: "Alerts") {
            SettingToggle(
                title: "Blink when an agent needs permission or an answer",
                isOn: $model.settings.alertWhenNeeded)
            SettingRow(title: "Remind me about waiting agents") {
                Picker(
                    "Remind me about waiting agents",
                    selection: $model.settings.waitReminderSeconds
                ) {
                    Text("Off").tag(0)
                    ForEach([15, 30, 60, 120], id: \.self) { seconds in
                        Text("\(seconds) seconds").tag(seconds)
                    }
                }
                .labelsHidden()
            }
            .disabled(!model.settings.alertWhenNeeded)
            SettingToggle(
                title: "Flash a checkmark when a task finishes", isOn: $model.settings.flashWhenDone
            )
            SettingToggle(
                title: "Show \"Listening\" while OpenWhispr is dictating",
                isOn: $model.settings.showDictation
            )
            .disabled(model.settings.localDictation)
        }
    }

    @ViewBuilder private var music: some View {
        SettingsCard(title: "Players") {
            SettingToggle(title: "Show music while it plays", isOn: $model.settings.showMusic)
            SettingToggle(
                title: "Show playback from browsers and QuickTime",
                detail: "Safari and Chrome need Allow JavaScript from Apple Events.",
                isOn: $model.settings.showExtraPlayers
            )
            .disabled(!model.settings.showMusic)
            SettingRow(
                title: "Music service",
                detail:
                    "Used by the Playing page's search, recents and queue."
            ) {
                Picker("Music service", selection: $model.settings.musicProvider) {
                    ForEach(MusicSource.allCases) { Text($0.name).tag($0) }
                }
                .labelsHidden()
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Cider API token")
                    .font(.system(size: 13, weight: .medium))
                SecureField("Cider API token", text: $model.settings.ciderToken)
                    .labelsHidden().settingsField()
                SettingNote(
                    "Create it in Cider → Settings → Connectivity."
                )
            }
            .disabled(!model.settings.showMusic)
        }
        SettingsCard(title: "Player") {
            if #available(macOS 14.2, *) {
                SettingToggle(
                    title: "Use real audio for the waveform",
                    detail: "Reads system audio levels.",
                    isOn: $model.settings.liveWaveform
                )
                .disabled(!model.settings.showMusic)
            }
            SettingToggle(
                title: "Animated album covers",
                detail: "Apple Music motion artwork, via Cider.",
                isOn: $model.settings.animatedCovers)
            SettingToggle(
                title: "Show synced lyrics in the expanded player",
                detail: "Looked up on lrclib.net.",
                isOn: $model.settings.showLyrics)
        }
    }

    @ViewBuilder private var agents: some View {
        SettingsCard(title: "Sessions") {
            SettingToggle(
                title: "Reply to idle Claude Code sessions from the panel",
                isOn: $model.settings.replyFromPanel)
            SettingToggle(
                title: "Allow or deny permission requests from the island",
                detail: "Hover the warning to answer.",
                isOn: $model.settings.answerPermissions)
            SettingRow(title: "Drop silent coding sessions after") {
                Picker(
                    "Drop silent coding sessions after",
                    selection: $model.settings.staleAgentMinutes
                ) {
                    ForEach([15, 30, 60, 180], id: \.self) { minutes in
                        Text(minutes < 60 ? "\(minutes) minutes" : "\(minutes / 60) h").tag(minutes)
                    }
                }
                .labelsHidden()
            }
        }
        SettingsCard(title: "Claude app chats") {
            SettingToggle(
                title: "Show chats from the Claude app",
                detail:
                    "Costs battery: Gamut reads the Claude app's window.",
                isOn: $model.settings.showClaudeChats)
            SettingToggle(
                title: "Pause chat tracking on battery", isOn: $model.settings.pauseChatsOnBattery
            )
            .disabled(!model.settings.showClaudeChats)
            SettingRow(title: "Keep chats listed for") {
                Picker("Keep chats listed for", selection: $model.settings.chatRetentionMinutes) {
                    ForEach([5, 15, 30, 60], id: \.self) { Text("\($0) minutes").tag($0) }
                }
                .labelsHidden()
            }
            .disabled(!model.settings.showClaudeChats)
        }
    }

    @ViewBuilder private var integrations: some View {
        SettingsCard(title: "T3 Code") {
            SettingToggle(
                title: "Show T3 Code threads",
                detail: "Read through the t3 command; no hooks needed.",
                isOn: $model.settings.showT3)
            SettingRow(title: "Chat controls") {
                Text(model.t3Connected ? "Connected" : "Not connected")
                    .foregroundStyle(.white.opacity(0.62))
            }
        }
        SettingsCard(title: "Agent hooks") {
            ForEach(AgentProvider.hooked, id: \.self) { provider in
                SettingRow(title: provider.name) {
                    HStack(spacing: 10) {
                        let installed = model.installedHooks.contains(provider)
                        Text(installed ? "Installed" : "Not installed")
                            .foregroundStyle(.white.opacity(0.62))
                        if installed {
                            Button("Remove") { model.onRemoveHooks(provider) }
                        } else {
                            Button("Install") { model.onInstallHooks(provider) }
                        }
                    }
                }
            }
            if model.installedHooks.contains(.codex) {
                SettingNote("Trust the hooks in Codex: Settings → Hooks, or /hooks.")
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

/// A bare app that shows only the Settings window (`Gamut settings-window`), so the real window
/// can be screenshotted without a second island fighting the installed one.
@MainActor enum SettingsPreviewApp {
    static func run(page: SettingsView.Page) {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let screen = NSScreen.main
        let model = NotchModel(
            geometry: NotchGeometry(
                screenFrame: screen?.frame ?? .zero, topLeftArea: nil, topRightArea: nil,
                visibleTop: screen?.frame.maxY ?? 0))
        let window = SettingsView.makeWindow(model: model, page: page)
        window.setContentSize(NSSize(width: 780, height: 600))
        window.center()
        window.makeKeyAndOrderFront(nil)
        app.activate()
        // For `screencapture -l`.
        print(window.windowNumber)
        fflush(stdout)
        app.run()
    }
}

extension SettingsView {
    /// The window: dark, with the content running under a transparent title bar.
    static func makeWindow(model: NotchModel, page: Page = .general) -> NSWindow {
        let window = NSWindow(
            contentViewController: NSHostingController(
                rootView: SettingsView(model: model, page: page)))
        window.title = "Gamut Settings"
        window.styleMask = [.titled, .closable, .resizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.appearance = NSAppearance(named: .darkAqua)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 700, height: 480)
        return window
    }
}

/// What the glass sits on: the desktop blurred and darkened, or the plain night ground where a
/// preview image has no window behind it.
private struct SettingsBackground: View {
    let still: Bool

    var body: some View {
        if still {
            Brand.night
        } else {
            ZStack {
                BlurBehindWindow()
                Color.black.opacity(0.45)
            }
        }
    }
}

private struct BlurBehindWindow: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
