import GamutCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var model: NotchModel

    var body: some View {
        Form {
            Section("General") {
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
            Section("Notch") {
                Toggle("Show music while it plays", isOn: $model.settings.showMusic)
                Toggle(isOn: $model.settings.showExtraPlayers) {
                    Text("Show playback from browsers and QuickTime")
                    Text("Safari and Chrome require Allow JavaScript from Apple Events.")
                }
                .disabled(!model.settings.showMusic)
                SecureField("Cider API token", text: $model.settings.ciderToken)
                    .disabled(!model.settings.showMusic)
                Text(
                    "Cider has no AppleScript. Create a token in Cider → Settings → Connectivity → Manage External Application Access."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                if #available(macOS 14.2, *) {
                    Toggle(isOn: $model.settings.liveWaveform) {
                        Text("Use real audio for the waveform")
                        Text("Uses system audio levels while the compact player is visible.")
                    }
                    .disabled(!model.settings.showMusic)
                }
                Toggle(isOn: $model.settings.showLyrics) {
                    Text("Show synced lyrics in the expanded player")
                    Text("Looks up the playing track's title and artist on lrclib.net.")
                }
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
                    "Open the agents panel when hovering the island",
                    isOn: $model.settings.openAgentsOnHover)
                Toggle(
                    "Show \"Listening\" while OpenWhispr is dictating",
                    isOn: $model.settings.showDictation
                )
                .disabled(model.settings.localDictation)
                Toggle(
                    "Dictate with Gamut: hold Right ⌘ (replaces OpenWhispr, quit it first)",
                    isOn: $model.settings.localDictation)
                Toggle(
                    "Tidy dictated text with a local model",
                    isOn: $model.settings.cleanupDictation
                )
                .disabled(!model.settings.localDictation)
                Toggle(
                    "Trackpad haptics when the island opens and closes",
                    isOn: $model.settings.haptics)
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
                Toggle(
                    "Flash a checkmark when a task finishes", isOn: $model.settings.flashWhenDone)
                Picker("Agents panel shortcut", selection: $model.settings.shortcut) {
                    Text("Double-tap ⌘").tag(GamutSettings.Shortcut.doubleCommand)
                    Text("Double-tap ⌥").tag(GamutSettings.Shortcut.doubleOption)
                    Text("Double-tap ⌃").tag(GamutSettings.Shortcut.doubleControl)
                }
            }
            Section("Agents") {
                Toggle(isOn: $model.settings.privacyMode) {
                    Text("Hide agent details")
                    Text("Turn on before sharing your screen to hide agent activity and alerts.")
                }
                Picker("Office characters", selection: $model.settings.characters) {
                    Text("Clawd").tag(GamutSettings.CharacterStyle.clawd)
                    Text("People").tag(GamutSettings.CharacterStyle.people)
                }
                Toggle(
                    "Reply to idle Claude Code sessions from the panel",
                    isOn: $model.settings.replyFromPanel)
                Toggle(isOn: $model.settings.answerPermissions) {
                    Text("Allow or deny permission requests from the island")
                    Text(
                        "Hover the warning to answer. Without an answer the terminal asks after a minute."
                    )
                }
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
                Picker(
                    "Drop silent coding sessions after",
                    selection: $model.settings.staleAgentMinutes
                ) {
                    ForEach([15, 30, 60, 180], id: \.self) { minutes in
                        Text(minutes < 60 ? "\(minutes) minutes" : "\(minutes / 60) h").tag(minutes)
                    }
                }
            }
            Section("Agent Hooks") {
                Toggle(isOn: $model.settings.showT3) {
                    Text("Show T3 Code threads")
                    Text("Read through the t3 command while T3 Code runs; no hooks needed.")
                }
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
            Section {
                HStack {
                    Spacer()
                    Button("Quit Gamut") { NSApp.terminate(nil) }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .onReceive(
            NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
        ) { _ in
            model.refreshLaunchAtLogin()
        }
    }
}
