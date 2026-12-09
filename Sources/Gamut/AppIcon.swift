import SwiftUI

/// The app icon: Clawd under a glowing notch on a night-sky squircle. Rendered to PNG by the
/// preview command and turned into `Resources/AppIcon.icns` by `scripts/make-icon.sh`.
struct AppIcon: View {
    /// Three islands growing downward, each in a hue of the gamut: the notch expanding.
    private let islands: [(width: CGFloat, color: Color)] = [
        (0.28, Color(hex: 0x7DD3FC)), (0.48, Color(hex: 0xC4B5FD)), (0.68, Color(hex: 0xFCD34D)),
    ]

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size.width
            let height = size * 0.14
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x1B1B2E), Color(hex: 0x09090F)],
                            startPoint: .top, endPoint: .bottom))
                VStack(spacing: size * 0.065) {
                    ForEach(Array(islands.enumerated()), id: \.offset) { _, island in
                        Capsule().fill(island.color)
                            .frame(width: size * island.width, height: height)
                    }
                }
                .offset(y: -size * 0.01)
            }
            .padding(size * 0.08)
        }
    }
}
