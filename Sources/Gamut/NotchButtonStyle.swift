import AppKit
import SwiftUI

/// A plain button that shows the hand cursor, so the island's buttons read as buttons.
struct NotchButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onHover { inside in
                guard isEnabled else { return }
                (inside ? NSCursor.pointingHand : NSCursor.arrow).set()
            }
    }
}

extension ButtonStyle where Self == NotchButtonStyle {
    static var notch: NotchButtonStyle { NotchButtonStyle() }
}
