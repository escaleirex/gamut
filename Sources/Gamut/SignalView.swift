import GamutCore
import SwiftUI

/// The island calling for the user, kept deliberately quiet: a small icon on the artwork while
/// music plays, plus a blinking outline while an agent waits. Without music the island stays hidden.
enum SignalView {
    static func blink(at date: Date) -> Double {
        0.5 + 0.5 * sin(date.timeIntervalSinceReferenceDate * 4)
    }

    static func outline(blink: Double, roundedTop: Bool) -> some View {
        let top: CGFloat = roundedTop ? 10 : 0
        return UnevenRoundedRectangle(
            topLeadingRadius: top, bottomLeadingRadius: 10, bottomTrailingRadius: 10,
            topTrailingRadius: top
        )
        .strokeBorder(Color(hex: 0xF59E0B).opacity(0.15 + 0.45 * blink), lineWidth: 1)
    }

    /// A blinking warning while an agent waits, a checkmark when it finishes.
    struct Icon: View {
        let signal: AttentionTracker.Signal
        let blink: Double
        let size: CGFloat

        var body: some View {
            switch signal {
            case .needsYou:
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: size, weight: .semibold))
                    .foregroundStyle(Color(hex: 0xF59E0B).opacity(0.5 + 0.4 * blink))
            case .done(let session):
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: size + 1, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x4ADE80).opacity(0.85))
                    .symbolEffect(.bounce, value: session.id)
            }
        }
    }
}

extension AttentionTracker.Signal {
    var isNeedsYou: Bool {
        if case .needsYou = self { return true }
        return false
    }
}
