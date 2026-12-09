import SwiftUI

/// The app icon: Clawd under a glowing notch on a night-sky squircle. Rendered to PNG by the
/// preview command and turned into `Resources/AppIcon.icns` by `scripts/make-icon.sh`.
struct AppIcon: View {
    /// The colours of the island's states, read round once: a gamut.
    private let hues: [Color] = [
        Color(hex: 0x7DD3FC), Color(hex: 0xA5B4FC), Color(hex: 0xC4B5FD), Color(hex: 0xF0ABFC),
        Color(hex: 0xFCD34D), Color(hex: 0x6EE7B7), Color(hex: 0x7DD3FC),
    ]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size.width
            let ring = AngularGradient(colors: hues, center: .center)
            let diameter = size * 0.52
            let dial = Circle()
                .trim(from: 0.07, to: 0.93)
                .stroke(ring, style: StrokeStyle(lineWidth: size * 0.075, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: diameter, height: diameter)
                .offset(y: size * 0.06)
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x1B1B2E), Color(hex: 0x09090F)],
                            startPoint: .top, endPoint: .bottom))
                dial.blur(radius: size * 0.05).opacity(0.7)
                dial
                Capsule()
                    .fill(.black)
                    .frame(width: size * 0.3, height: size * 0.09)
                    .offset(y: -size * 0.2)
            }
            .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
            .padding(size * 0.08)
        }
    }
}
