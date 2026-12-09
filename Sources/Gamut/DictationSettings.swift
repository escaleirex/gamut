import AppKit
import GamutCore
import SwiftUI

/// Waits for the next key or combination and makes it the dictation key.
@MainActor
final class KeyCapture {
    private var monitor: Any?
    private var pending: (code: UInt16, flag: UInt, name: String)?

    func begin(_ model: NotchModel) {
        end(model)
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
        pending = nil
        model.capturingDictationKey = false
    }

    /// Returns true when the event was used up.
    private func handle(_ event: NSEvent, _ model: NotchModel) -> Bool {
        let bits = UInt(event.modifierFlags.rawValue)
        if event.type == .flagsChanged {
            guard let info = DictationKey.modifier(forKeyCode: event.keyCode) else { return true }
            if bits & info.flag != 0 {
                pending = (event.keyCode, info.flag, info.name)
            } else if let pending, pending.code == event.keyCode {
                model.settings.dictationKey = DictationKey(
                    keyCode: pending.code, modifierOnly: true, modifiers: 0, name: pending.name)
                end(model)
            }
            return true
        }
        if event.keyCode == 53 {
            end(model)
            return true
        }
        let function = Self.functionNumber(event)
        let modifiers = bits & DictationKey.mask
        // A plain letter would be typed all the time, so a combination needs a modifier.
        guard modifiers != 0 || function != nil else { return true }
        pending = nil
        model.settings.dictationKey = DictationKey(
            keyCode: event.keyCode, modifierOnly: false, modifiers: modifiers,
            name: DictationKey.symbols(for: modifiers) + Self.name(of: event, function))
        end(model)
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
    @Bindable var model: NotchModel
    @State private var capture = KeyCapture()

    private var speech: SpeechModel { SpeechModel.named(model.settings.speechModel) }
    private var cleanup: CleanupModel { CleanupModel.named(model.settings.cleanupModel) }
    private var control: DictationController? { model.dictationControl }

    var body: some View {
        Section("Dictation") {
            Toggle(isOn: $model.settings.localDictation) {
                Text("Dictate with Gamut")
                Text("Replaces OpenWhispr. Quit it first, or both would type the text.")
            }
            LabeledContent("Hold to dictate") {
                HStack {
                    Button(
                        model.capturingDictationKey
                            ? "Press a key…" : model.settings.dictationKey.name
                    ) {
                        if model.capturingDictationKey {
                            capture.end(model)
                        } else {
                            capture.begin(model)
                        }
                    }
                    if model.settings.dictationKey != .rightCommand {
                        Button("Reset") { model.settings.dictationKey = .rightCommand }
                    }
                }
            }
            Text(
                "A modifier on its own (⌘ ⌥ ⌃ ⇧ Fn) or a combination such as ⌃⌥Space. Esc cancels."
            )
            .font(.caption).foregroundStyle(.secondary)
        }
        Section("Speech model") {
            Picker("Model", selection: $model.settings.speechModel) {
                ForEach(SpeechModel.all) { item in
                    Text("\(item.name) · \(item.size) · \(item.languages)\(fit(item.size))")
                        .tag(item.id)
                }
            }
            modelStatus(
                detail: speech.detail, present: control?.isDownloaded(speech) ?? false,
                size: speech.size
            ) { control?.download(speech: speech) }
        }
        Section("Cleanup") {
            Toggle("Tidy dictated text with a local model", isOn: $model.settings.cleanupDictation)
            if model.settings.cleanupDictation {
                Picker("Model", selection: $model.settings.cleanupModel) {
                    ForEach(CleanupModel.all) { item in
                        Text("\(item.name) · \(item.size)\(fit(item.size))").tag(item.id)
                    }
                }
                modelStatus(
                    detail: "A small language model that runs on this Mac.",
                    present: control?.isDownloaded(cleanup) ?? false, size: cleanup.size
                ) { control?.download(cleanup: cleanup) }
            }
        }
        if let progress = model.dictationProgress {
            Section { Text(progress).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private func fit(_ size: String) -> String {
        MemoryFit.of(size: size, memory: ProcessInfo.processInfo.physicalMemory).note
    }

    private func modelStatus(
        detail: String, present: Bool, size: String, download: @escaping () -> Void
    ) -> some View {
        HStack {
            Text(detail).font(.caption).foregroundStyle(.secondary)
            Spacer()
            if present {
                Label("On this Mac", systemImage: "checkmark.circle.fill")
                    .font(.caption).foregroundStyle(.green)
            } else {
                Button("Download \(size)", action: download)
                    .disabled(model.dictationProgress != nil)
            }
        }
    }
}
