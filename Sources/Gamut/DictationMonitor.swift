import AppKit
import CoreAudio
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

/// "Listening": the island opened downward, with live-looking bars.
struct DictationView: View {
    let model: NotchModel

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: model.geometry.notch.height)
            HStack(spacing: 10) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(T3Status.waiting)
                Text("Listening…")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                TimelineView(.animation(minimumInterval: 1.0 / 20, paused: model.renderingStill)) {
                    timeline in
                    let time =
                        model.renderingStill ? 1 : timeline.date.timeIntervalSinceReferenceDate
                    HStack(spacing: 3) {
                        ForEach(0..<7, id: \.self) { index in
                            Capsule()
                                .fill(T3Status.waiting)
                                .frame(
                                    width: 3,
                                    height: 6 + 14 * abs(sin(time * 5 + Double(index) * 0.9)))
                        }
                    }
                    .frame(height: 22)
                }
            }
            .padding(.horizontal, 20)
            .frame(height: NotchLayout.dictatingSize.height)
        }
    }
}
