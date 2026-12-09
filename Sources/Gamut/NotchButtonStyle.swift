import AppKit
import SwiftUI

/// A plain button that shows the hand cursor, so the island's buttons read as buttons.
struct NotchButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        // The island is a non-activating panel: AppKit puts the arrow back on every mouse move,
        // so the hand is set on every move over a button. Nothing resets it on exit, which would
        // flash the arrow between two neighbouring buttons; AppKit does that by itself.
        configuration.label.onContinuousHover { phase in
            if isEnabled, case .active = phase { NSCursor.pointingHand.set() }
        }
    }
}

/// Gamut never becomes the frontmost app, and the system ignores cursors set by background apps.
/// This WindowServer connection property lifts that for the island (a private API, which Gamut
/// already allows itself).
enum BackgroundCursor {
    @_silgen_name("CGSMainConnectionID") private static func connection() -> Int32
    @_silgen_name("CGSSetConnectionProperty") private static func setProperty(
        _ connection: Int32, _ target: Int32, _ key: CFString, _ value: CFTypeRef
    ) -> Int32

    static func enable() {
        let id = connection()
        _ = setProperty(id, id, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }
}

extension ButtonStyle where Self == NotchButtonStyle {
    static var notch: NotchButtonStyle { NotchButtonStyle() }
}
