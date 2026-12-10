import AppKit
import CoreAudio

/// Pauses and resumes whatever is playing, in any app, the way the keyboard's play key does.
enum SystemAudio {
    /// True while any app is sending sound to the default output.
    static var isPlaying: Bool {
        var device = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        guard
            AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device)
                == noErr
        else { return false }
        var running: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        address.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &running) == noErr
        else { return false }
        return running != 0
    }

    /// Needs Accessibility, like typing the dictated text does.
    static func pressPlayPause() {
        for down in [true, false] {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00)
            NSEvent.otherEvent(
                with: .systemDefined, location: .zero, modifierFlags: flags, timestamp: 0,
                windowNumber: 0, context: nil, subtype: 8,
                data1: (Int(NX_KEYTYPE_PLAY) << 16) | (down ? 0xA00 : 0xB00), data2: -1
            )?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}
