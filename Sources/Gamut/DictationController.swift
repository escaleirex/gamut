import AVFoundation
import AppKit
import CoreAudio
import GamutCore

/// An audio input the Mac knows about, for picking the dictation microphone.
struct Microphone: Identifiable, Hashable {
    let id: String  // Core Audio UID, stable across launches
    let name: String
    let device: AudioDeviceID

    static var all: [Microphone] {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else {
            return []
        }
        var devices = [AudioDeviceID](
            repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &devices) == noErr
        else { return [] }
        return devices.compactMap { device in
            var streams = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain)
            var bytes: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(device, &streams, 0, nil, &bytes) == noErr,
                bytes > 0,
                let id = string(device, kAudioDevicePropertyDeviceUID),
                let name = string(device, kAudioObjectPropertyName)
            else { return nil }
            return Microphone(id: id, name: name, device: device)
        }
    }

    private static func string(_ device: AudioDeviceID, _ selector: AudioObjectPropertySelector)
        -> String?
    {
        var address = AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr
        else { return nil }
        return value?.takeRetainedValue() as String?
    }
}

/// Takes audio from the microphone for the length of one dictation.
final class Recorder: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var samples: [Float] = []
    private var recent: Float = 0

    /// Records from the microphone with this UID, or the system's input when it is empty
    /// or the device is gone (unplugged headset).
    func start(microphone: String = "") throws {
        let input = engine.inputNode
        if !microphone.isEmpty, let unit = input.audioUnit,
            var device = Microphone.all.first(where: { $0.id == microphone })?.device
        {
            AudioUnitSetProperty(
                unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device,
                UInt32(MemoryLayout<AudioDeviceID>.size))
        }
        let format = input.outputFormat(forBus: 0)
        guard
            let target = AVAudioFormat(
                commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false
            ),
            let converter = AVAudioConverter(from: format, to: target)
        else { throw CocoaError(.featureUnsupported) }
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [self] buffer, _ in
            let capacity =
                AVAudioFrameCount(Double(buffer.frameLength) * 16_000 / format.sampleRate) + 32
            guard let out = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else {
                return
            }
            nonisolated(unsafe) var supplied = false
            converter.convert(to: out, error: nil) { _, status in
                if supplied {
                    status.pointee = .noDataNow
                    return nil
                }
                supplied = true
                status.pointee = .haveData
                return buffer
            }
            guard let data = out.floatChannelData else { return }
            let block = Array(UnsafeBufferPointer(start: data[0], count: Int(out.frameLength)))
            lock.lock()
            samples += block
            recent = Dictation.level(of: block)
            lock.unlock()
        }
        try engine.start()
    }

    var snapshot: [Float] { lock.withLock { samples } }
    var level: Float { lock.withLock { recent } }

    func stop() -> [Float] {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        return snapshot
    }
}

/// Hold Right ⌘ to dictate: Gamut listens, shows the words as they come, tidies them with a
/// local model and types them where the cursor is. Everything stays on this Mac.
@MainActor
final class DictationController {
    private let model: NotchModel
    let engine = LocalEngine()
    private var recorder: Recorder?
    private var held = false
    /// The key being held asks for the rewrite (what was meant) instead of the plain cleanup.
    private var rewriting = false
    /// How the media was paused, so it can be resumed the same way: Gamut's own player
    /// controls, or the play key for anything else.
    private var pausedMedia: PausedMedia?

    private enum PausedMedia: Equatable { case player, key }
    private var recording = false
    private var beginning = false
    private var preparing = false
    private var starter: Task<Void, Never>?
    private var live: Task<Void, Never>?
    private var ticker: Timer?
    private var monitors: [Any] = []

    init(model: NotchModel) {
        self.model = model
    }

    private var vocabulary: [String] { Dictation.terms(from: model.settings.dictationVocabulary) }
    private var speechModel: SpeechModel { SpeechModel.named(model.settings.speechModel) }
    private var cleanupModel: CleanupModel { CleanupModel.named(model.settings.cleanupModel) }

    func start() {
        Task {
            // Apple's models are listed by language and checked before anything is prepared.
            model.appleSpeechLocales = await AppleSpeech.locales()
            await AppleSpeech.refresh()
            // The speech and cleanup engines come with Gamut: fetched once, quietly, on the
            // first launch (38 MB), so dictation and cleanup never need OpenWhispr.
            try? await engine.installEngines()
            if model.settings.localDictation, !engine.isDownloaded(speechModel) {
                await prepare(inIsland: true)
            }
        }
        let handler: (NSEvent) -> Void = { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }
        let kinds: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .keyUp]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: kinds, handler: handler) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(
            matching: kinds,
            handler: { event in
                handler(event)
                return event
            })
        {
            monitors.append(local)
        }
    }

    // MARK: Key

    private func handle(_ event: NSEvent) {
        guard model.settings.localDictation, !model.capturingDictationKey else { return }
        let mode = model.settings.rewriteMode
        handle(event, model.settings.dictationKey, rewrite: mode == .always)
        if mode == .hotkey { handle(event, model.settings.rewriteKey, rewrite: true) }
    }

    private func handle(_ event: NSEvent, _ key: DictationKey, rewrite: Bool) {
        let press = { self.press($0, rewrite: rewrite) }
        if key.isChord {
            if event.type == .keyDown {
                if held && !recording { starter?.cancel() }
                return
            }
            guard event.type == .flagsChanged else { return }
            let bits = UInt(event.modifierFlags.rawValue) & DictationKey.chordMask
            press(bits == key.modifiers)
        } else if key.modifierOnly {
            if event.type == .keyDown {
                // The modifier with another key is a shortcut, not a dictation.
                if held && !recording { starter?.cancel() }
                return
            }
            guard event.type == .flagsChanged, event.keyCode == key.keyCode,
                let flag = DictationKey.modifier(forKeyCode: key.keyCode)?.flag
            else { return }
            press(event.modifierFlags.rawValue & flag != 0)
        } else if event.keyCode == key.keyCode {
            if event.type == .keyDown, !event.isARepeat,
                DictationKey.modifiers(of: event.modifierFlags.rawValue, keyCode: event.keyCode)
                    == key.modifiers
            {
                press(true)
            } else if event.type == .keyUp {
                press(false)
            }
        }
    }

    private func press(_ down: Bool, rewrite: Bool) {
        if down && !held {
            held = true
            rewriting = rewrite
            let delay = model.settings.dictationDelay
            starter = Task {
                if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
                guard !Task.isCancelled, held else { return }
                await begin()
            }
        } else if !down && held && rewriting == rewrite {
            held = false
            starter?.cancel()
            if recording { finish() }
        }
    }

    // MARK: Setup

    /// Gets the engine and the chosen models ready, with the progress in the island or, when
    /// started from the settings, in the settings. Nothing is recorded meanwhile.
    func prepare(inIsland: Bool) async {
        guard !preparing else { return }
        preparing = true
        defer { preparing = false }
        let report: LocalEngine.Progress = { [model] message in
            if inIsland {
                model.dictationStatus = message
            } else {
                model.dictationProgress = message
            }
        }
        if inIsland {
            model.dictating = true
            model.dictationText = ""
        }
        report("Getting the models ready…")
        do {
            try await engine.prepare(
                speech: speechModel, cleanup: model.settings.cleanupDictation ? cleanupModel : nil,
                progress: report)
            // Asked here, once, rather than in the middle of the first dictation.
            _ = await microphoneAllowed()
            if inIsland {
                model.dictationStatus = "Ready: hold \(model.settings.dictationKey.name) and talk."
                try? await Task.sleep(for: .seconds(2))
                reset()
            }
            model.dictationProgress = nil
        } catch {
            model.dictationFailed = true
            model.dictationProgress = error.localizedDescription
            if inIsland { flash(error.localizedDescription) }
        }
    }

    /// Downloads one model picked in the settings.
    func download(speech: SpeechModel) {
        Task {
            model.dictationFailed = false
            do {
                if speech.appleLocale == nil {
                    try await engine.installEngines { [model] in model.dictationProgress = $0 }
                }
                try await engine.download(speech) { [model] in model.dictationProgress = $0 }
                model.dictationProgress = nil
            } catch { fail(error) }
        }
    }

    private func fail(_ error: Error) {
        model.dictationFailed = true
        model.dictationProgress = error.localizedDescription
    }

    func download(cleanup: CleanupModel) {
        Task {
            model.dictationFailed = false
            do {
                if !cleanup.isApple {
                    try await engine.installEngines { [model] in model.dictationProgress = $0 }
                }
                try await engine.download(cleanup) { [model] in model.dictationProgress = $0 }
                model.dictationProgress = nil
            } catch { fail(error) }
        }
    }

    func isDownloaded(_ speech: SpeechModel) -> Bool { engine.isDownloaded(speech) }
    func isDownloaded(_ cleanup: CleanupModel) -> Bool { engine.isDownloaded(cleanup) }

    // MARK: Recording

    private func begin() async {
        // A second press while the first is still starting (waiting on the microphone prompt,
        // say) must not start a second recording.
        guard !recording, !beginning else { return }
        beginning = true
        defer { beginning = false }
        if !NSRunningApplication.runningApplications(
            withBundleIdentifier: DictationMonitor.bundleID
        )
        .isEmpty {
            return flash("Quit OpenWhispr: both would type the text.")
        }
        guard await microphoneAllowed() else {
            return flash("Allow the microphone for Gamut in System Settings → Privacy.")
        }
        guard held else { return }
        guard engine.isDownloaded(speechModel) else { return await prepare(inIsland: true) }
        pauseMedia()
        let recorder = Recorder()
        do {
            try recorder.start(microphone: model.settings.microphoneID)
        } catch {
            resumeMedia()
            return flash("The microphone could not start.")
        }
        self.recorder = recorder
        recording = true
        model.dictationText = ""
        model.dictationStatus = nil
        model.dictationLevels = []
        model.dictating = true
        ticker = Timer.scheduledTimer(withTimeInterval: 0.06, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        engine.warm(
            speech: speechModel,
            cleanup: model.settings.cleanupDictation || rewriting ? cleanupModel : nil,
            idleSeconds: model.settings.engineIdleSeconds)
        live = Task { await liveLoop(recorder) }
    }

    private func tick() {
        guard let recorder else { return }
        model.dictationLevels = Array((model.dictationLevels + [recorder.level]).suffix(7))
    }

    /// Re-reads the last seconds of audio while the key is held, so the words show as they come.
    private func liveLoop(_ recorder: Recorder) async {
        while recording && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(700))
            let samples = Array(recorder.snapshot.suffix(16_000 * 25))
            guard recording, samples.count > 8_000,
                let text = try? await engine.transcribe(
                    samples, using: speechModel, vocabulary: vocabulary), recording
            else { continue }
            model.dictationText = text
        }
    }

    private func pauseMedia() {
        guard model.settings.pauseMediaWhileDictating, pausedMedia == nil else { return }
        if let track = model.nowPlaying {
            // A player Gamut knows about says whether it plays; a paused one is left alone, or
            // the key press would start it and stopping the dictation would stop it again.
            guard track.isPlaying else { return }
            model.perform(.togglePlayPause)
            pausedMedia = .player
        } else if SystemAudio.isPlaying {
            // Some other app is sending sound: the play key stops it. If the output keeps
            // running, nothing was playing (a silent stream, say) and the key started something,
            // so it is pressed again.
            SystemAudio.pressPlayPause()
            pausedMedia = .key
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                guard pausedMedia == .key, SystemAudio.isPlaying else { return }
                SystemAudio.pressPlayPause()
                pausedMedia = nil
            }
        }
    }

    private func resumeMedia() {
        switch pausedMedia {
        case .player: model.perform(.togglePlayPause)
        case .key: SystemAudio.pressPlayPause()
        case nil: break
        }
        pausedMedia = nil
    }

    private func finish() {
        recording = false
        let rewrite = rewriting
        resumeMedia()
        ticker?.invalidate()
        live?.cancel()
        let samples = recorder?.stop() ?? []
        recorder = nil
        model.dictationLevels = []
        guard samples.count > 4_800 else { return reset() }
        model.dictationStatus = "Transcribing…"
        Task {
            do {
                var text = try await engine.transcribe(
                    samples, using: speechModel, vocabulary: vocabulary)
                if model.settings.cleanupDictation || rewrite, engine.isDownloaded(cleanupModel),
                    !text.isEmpty
                {
                    model.dictationText = text
                    model.dictationStatus = rewrite ? "Rewriting…" : "Cleaning up…"
                    text =
                        await engine.clean(
                            text, using: cleanupModel, rewrite: rewrite, vocabulary: vocabulary)
                        ?? text
                }
                // The text goes straight into the field: the island never shows the result.
                if !text.isEmpty, !Self.type(text) {
                    flash("Copied. Allow Gamut in Privacy › Accessibility to type it.")
                    return
                }
                reset()
            } catch {
                flash(error.localizedDescription)
            }
        }
    }

    private func reset() {
        model.dictating = false
        model.dictationText = ""
        model.dictationStatus = nil
        model.dictationLevels = []
    }

    /// Shows a short problem in the island, then closes it.
    private func flash(_ message: String) {
        recording = false
        resumeMedia()
        model.dictationText = ""
        model.dictationStatus = message
        model.dictating = true
        Task {
            try? await Task.sleep(for: .seconds(3))
            if !recording { reset() }
        }
    }

    /// One question at a time: presses while macOS is still asking wait for the same answer
    /// instead of asking again.
    private var microphoneRequest: Task<Bool, Never>?

    private func microphoneAllowed() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined:
            let request =
                microphoneRequest ?? Task { await AVCaptureDevice.requestAccess(for: .audio) }
            microphoneRequest = request
            return await request.value
        default: return false
        }
    }

    /// Puts the text on the pasteboard, presses ⌘V, and gives the old contents back. Without
    /// Accessibility macOS drops the keystroke silently, so then the text stays on the
    /// pasteboard for a manual ⌘V and the system's permission prompt opens; false says so.
    private static func type(_ text: String) -> Bool {
        let board = NSPasteboard.general
        let previous = board.string(forType: .string)
        board.clearContents()
        board.setString(text, forType: .string)
        guard AXIsProcessTrusted() else {
            _ = AXIsProcessTrustedWithOptions(
                ["AXTrustedCheckOptionPrompt" as CFString: true] as CFDictionary)
            return false
        }
        let source = CGEventSource(stateID: .combinedSessionState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: 9, keyDown: down)
            event?.flags = .maskCommand
            event?.post(tap: .cgAnnotatedSessionEventTap)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            board.clearContents()
            if let previous { board.setString(previous, forType: .string) }
        }
        return true
    }
}
