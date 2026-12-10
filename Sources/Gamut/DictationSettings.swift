import AppKit
import GamutCore
import SwiftUI

/// Waits for the next key or combination and hands it over: a modifier on its own, several
/// modifiers together (⌃⌥), or a key with modifiers (⌃⌥Space).
@MainActor
final class KeyCapture {
    private var monitor: Any?
    private var peak: UInt = 0
    private var lastCode: UInt16 = 0
    private var apply: ((DictationKey) -> Void)?

    func begin(_ model: NotchModel, apply: @escaping (DictationKey) -> Void) {
        end(model)
        self.apply = apply
        model.capturingDictationKey = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) {
            [weak self, weak model] event in
            guard let self, let model else { return event }
            let swallowed = MainActor.assumeIsolated { self.handle(event, model) }
            return swallowed ? nil : event
        }
    }

    func end(_ model: NotchModel) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        peak = 0
        apply = nil
        model.capturingDictationKey = false
    }

    private func finish(_ key: DictationKey, _ model: NotchModel) {
        apply?(key)
        end(model)
    }

    /// Returns true when the event was used up.
    private func handle(_ event: NSEvent, _ model: NotchModel) -> Bool {
        let bits = UInt(event.modifierFlags.rawValue)
        if event.type == .flagsChanged {
            guard let info = DictationKey.modifier(forKeyCode: event.keyCode) else { return true }
            let held = bits & DictationKey.chordMask
            if held != 0 {
                peak |= held
                if bits & info.flag != 0 { lastCode = event.keyCode }
            } else if peak != 0 {
                // Everything is up: one modifier is that very key, several are a chord.
                if peak.nonzeroBitCount == 1,
                    let single = DictationKey.modifier(forKeyCode: lastCode)
                {
                    finish(
                        DictationKey(
                            keyCode: lastCode, modifierOnly: true, modifiers: 0, name: single.name),
                        model)
                } else {
                    finish(.chord(peak), model)
                }
            }
            return true
        }
        if event.keyCode == 53 {
            end(model)
            return true
        }
        let function = Self.functionNumber(event)
        let modifiers = DictationKey.modifiers(of: bits, keyCode: event.keyCode)
        // A plain letter would be typed all the time, so a combination needs a modifier.
        guard modifiers != 0 || function != nil else { return true }
        finish(
            DictationKey(
                keyCode: event.keyCode, modifierOnly: false, modifiers: modifiers,
                name: DictationKey.symbols(for: modifiers) + Self.name(of: event, function)),
            model)
        return true
    }

    /// F1…F20 arrive as private-use characters from U+F704.
    private static func functionNumber(_ event: NSEvent) -> Int? {
        guard let scalar = event.charactersIgnoringModifiers?.unicodeScalars.first?.value,
            (0xF704...0xF717).contains(scalar)
        else { return nil }
        return Int(scalar - 0xF704) + 1
    }

    private static func name(of event: NSEvent, _ function: Int?) -> String {
        if let function { return "F\(function)" }
        switch event.keyCode {
        case 49: return "Space"
        case 36: return "Return"
        case 48: return "Tab"
        case 51: return "Delete"
        default: return event.charactersIgnoringModifiers?.uppercased() ?? "Key \(event.keyCode)"
        }
    }
}

/// The dictation settings: the key, the speech model and the cleanup model, each with what it
/// is and whether it is on this Mac yet.
struct DictationSettingsSection: View {
    @State private var microphones: [Microphone] = []
    @Bindable var model: NotchModel

    private var speech: SpeechModel { SpeechModel.named(model.settings.speechModel) }
    private var cleanup: CleanupModel { CleanupModel.named(model.settings.cleanupModel) }
    private var control: DictationController? { model.dictationControl }

    var body: some View {
        SettingsCard(title: "Recording") {
            SettingToggle(
                title: "Dictate with Gamut",
                detail:
                    "Quit OpenWhispr first, or both would type.",
                isOn: $model.settings.localDictation)
            SettingToggle(
                title: "Pause music and video while dictating",
                isOn: $model.settings.pauseMediaWhileDictating)
            SettingRow(
                title: "Hold to dictate",
                detail:
                    "A modifier or a combination. Esc cancels."
            ) {
                HStack {
                    KeyRecorder(model: model, key: $model.settings.dictationKey)
                    if model.settings.dictationKey != .rightCommand {
                        Button("Reset") { model.settings.dictationKey = .rightCommand }
                    }
                }
            }
            SettingRow(title: "Microphone") {
                Picker("Microphone", selection: $model.settings.microphoneID) {
                    Text("System default").tag("")
                    ForEach(microphones) { Text($0.name).tag($0.id) }
                    if !model.settings.microphoneID.isEmpty,
                        !microphones.contains(where: { $0.id == model.settings.microphoneID })
                    {
                        Text("Not connected · uses the default").tag(model.settings.microphoneID)
                    }
                }
                .labelsHidden()
                .onAppear { microphones = Microphone.all }
            }
            SettingRow(
                title: "Hold before it starts",
                detail:
                    "A shorter press stays a normal key press."
            ) {
                HStack {
                    // No `step`: macOS would draw a tick for every one of them.
                    Slider(
                        value: Binding(
                            get: { model.settings.dictationDelay },
                            set: { model.settings.dictationDelay = ($0 * 20).rounded() / 20 }),
                        in: 0...1.5
                    )
                    .frame(width: 160)
                    .accessibilityLabel("Hold before it starts")
                    Text(
                        model.settings.dictationDelay.formatted(
                            .number.precision(.fractionLength(2))) + " s"
                    )
                    .monospacedDigit().frame(width: 44, alignment: .trailing)
                }
            }
        }
        SettingsCard(title: "Speech model") {
            SettingRow(title: "Model") {
                Picker("Model", selection: $model.settings.speechModel) {
                    ForEach(model.appleSpeechLocales.map(SpeechModel.apple) + SpeechModel.all) {
                        item in
                        Text(
                            "\(item.name) · \(item.size) · \(item.languages)\(item.appleLocale == nil ? fit(item.size) : "")"
                        )
                        .tag(item.id)
                    }
                }
                .labelsHidden()
            }
            modelStatus(
                detail: speech.detail, present: control?.isDownloaded(speech) ?? false,
                size: speech.appleLocale == nil ? speech.size : "language"
            ) { control?.download(speech: speech) }
        }
        SettingsCard(title: "Cleanup") {
            SettingToggle(
                title: "Tidy dictated text with a local model",
                isOn: $model.settings.cleanupDictation
            )
            if model.settings.cleanupDictation {
                SettingRow(title: "Model") {
                    Picker("Model", selection: $model.settings.cleanupModel) {
                        ForEach(CleanupModel.all) { item in
                            Text("\(item.name) · \(item.size)\(item.isApple ? "" : fit(item.size))")
                                .tag(item.id)
                        }
                    }
                    .labelsHidden()
                }
                modelStatus(
                    detail: cleanup.isApple
                        ? "The model built into macOS. Needs Apple Intelligence turned on."
                        : "A small language model that runs on this Mac.",
                    present: control?.isDownloaded(cleanup) ?? false, size: cleanup.size,
                    canDownload: !cleanup.isApple
                ) { control?.download(cleanup: cleanup) }
            }
        }
        SettingsCard(title: "Rewrite") {
            SettingRow(
                title: "Say what I meant",
                detail:
                    "Writes what you meant, not the rambling, in the same language."
            ) {
                Picker("Say what I meant", selection: $model.settings.rewriteMode) {
                    Text("Off: only tidy").tag(GamutSettings.RewriteMode.off)
                    Text("Always, instead of tidying").tag(GamutSettings.RewriteMode.always)
                    Text("With its own key").tag(GamutSettings.RewriteMode.hotkey)
                }
                .labelsHidden()
            }
            if model.settings.rewriteMode == .hotkey {
                SettingRow(title: "Hold to rewrite") {
                    HStack {
                        KeyRecorder(model: model, key: $model.settings.rewriteKey)
                        if model.settings.rewriteKey != .rightOption {
                            Button("Reset") { model.settings.rewriteKey = .rightOption }
                        }
                    }
                }
            }
        }
        SettingsCard(title: "Vocabulary") {
            TextField("Names and terms I use", text: $model.settings.dictationVocabulary)
                .settingsField()
            SettingNote(
                "Separated by commas. Helps with names heard as words (Claude as cloud)."
            )
        }
        SettingsCard(title: "Memory") {
            SettingRow(
                title: "Free the models after",
                detail: "The next dictation starts a few seconds slower."
            ) {
                Picker("Free the models after", selection: $model.settings.engineIdleSeconds) {
                    ForEach([60, 120, 300, 900], id: \.self) { seconds in
                        Text("\(seconds / 60) min without dictating").tag(seconds)
                    }
                }
                .labelsHidden()
            }
        }
        if let progress = model.dictationProgress {
            SettingNote(progress)
        }
    }

    private func fit(_ size: String) -> String {
        MemoryFit.of(size: size, memory: ProcessInfo.processInfo.physicalMemory).note
    }

    private func modelStatus(
        detail: String, present: Bool, size: String, canDownload: Bool = true,
        download: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            SettingNote(detail).frame(maxWidth: .infinity, alignment: .leading)
            if present {
                Label("On this Mac", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color(hex: 0x6EE7A0))
            } else if canDownload {
                Button("Download \(size)", action: download)
                    .disabled(model.dictationProgress != nil && !model.dictationFailed)
            }
        }
    }
}

/// A button that records a shortcut: press the keys, then let go. Esc cancels.
struct KeyRecorder: View {
    static let hint =
        "Press the keys, then let go. Esc cancels."

    let model: NotchModel
    @Binding var key: DictationKey
    @State private var capture = KeyCapture()
    @State private var recording = false

    var body: some View {
        Button(recording ? "Press keys…" : key.name) {
            if recording {
                capture.end(model)
                recording = false
            } else {
                recording = true
                capture.begin(model) { recorded in
                    key = recorded
                    recording = false
                }
            }
        }
        // Esc or a click elsewhere ends the capture without a result.
        .onChange(of: model.capturingDictationKey) { _, now in if !now { recording = false } }
    }
}
