import AppKit
import CoreAudio
import GamutCore
import SwiftUI

/// Notices when a dictation app is recording: it is running and the default microphone is in
/// use. Neither OpenWhispr nor macOS says "dictating" directly, so this is the closest signal;
/// a call in another app while OpenWhispr is open counts too.
@MainActor
final class DictationMonitor {
    static let bundleID = "com.gizmolabs.openwhispr"
    private let model: NotchModel
    private var timer: Timer?

    init(model: NotchModel) {
        self.model = model
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer?.tolerance = 0.2
    }

    private func poll() {
        // Gamut's own dictation drives the island itself.
        guard !model.settings.localDictation else { return }
        let active =
            model.settings.showDictation
            && !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID)
                .isEmpty
            && Self.microphoneInUse()
        if model.dictating != active { model.dictating = active }
    }

    private static func microphoneInUse() -> Bool {
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard
            AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
                == noErr, device != 0
        else { return false }
        var running: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        address.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &running) == noErr
            && running != 0
    }
}

/// "Listening": mic and bars on the notch ears and, once words arrive, the text below.
struct DictationView: View {
    let model: NotchModel

    private var message: String {
        model.dictationStatus ?? Dictation.tail(of: model.dictationText)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "mic.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(T3Status.waiting)
                    .frame(width: NotchLayout.dictatingEar - 6)
                Spacer(minLength: model.geometry.notch.width)
                bars.frame(width: NotchLayout.dictatingEar - 6)
            }
            .padding(.horizontal, 3)
            .frame(height: model.geometry.notch.height)
            if model.dictationHasText {
                Text(message)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(model.dictationStatus == nil ? 0.92 : 0.55))
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 22)
                    .padding(.top, 4)
                    .padding(.bottom, 16)
                    .transition(.opacity)
            }
        }
    }

    /// Follows the microphone for Gamut's own dictation, and sways on its own when the audio
    /// belongs to another app.
    private var bars: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: model.renderingStill)) {
            timeline in
            let time = model.renderingStill ? 1 : timeline.date.timeIntervalSinceReferenceDate
            let levels = model.dictationLevels
            HStack(spacing: 3) {
                ForEach(0..<7, id: \.self) { index in
                    let height: Double =
                        levels.isEmpty
                        ? 6 + 14 * abs(sin(time * 5 + Double(index) * 0.9))
                        : 4 + 18
                            * Double(
                                levels[max(0, min(levels.count - 1, index - (7 - levels.count)))])
                    Capsule()
                        .fill(T3Status.waiting)
                        .frame(width: 3, height: height)
                }
            }
            .frame(height: 22)
        }
    }
}
