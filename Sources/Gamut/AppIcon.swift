import SwiftUI

/// The app icon: Clawd under a glowing notch on a night-sky squircle. Rendered to PNG by the
/// preview command and turned into `Resources/AppIcon.icns` by `scripts/make-icon.sh`.
struct AppIcon: View {
    /// The G is one island: a pill with its upper right opened and a bar pointing in. Drawn on
    /// a 256-unit grid, filled with the hues of the gamut.
    private var letter: some View {
        ZStack {
            Capsule()
                .stroke(.black, lineWidth: 30)
                .frame(width: 168, height: 96)
                .position(x: 128, y: 128)
                .mask {
                    Path { path in
                        path.addRect(CGRect(x: 0, y: 0, width: 256, height: 256))
                        path.addRect(CGRect(x: 164, y: 0, width: 100, height: 113))
                    }
                    .fill(style: FillStyle(eoFill: true))
                }
            Rectangle().fill(.black).frame(width: 63, height: 30).position(x: 191.5, y: 128)
        }
        .frame(width: 256, height: 256)
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size.width
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x1B1B2E), Color(hex: 0x09090F)],
                            startPoint: .top, endPoint: .bottom))
                LinearGradient(
                    colors: [Color(hex: 0x7DD3FC), Color(hex: 0xC4B5FD), Color(hex: 0xFCD34D)],
                    startPoint: .leading, endPoint: .trailing
                )
                .mask { letter }
                .frame(width: 256, height: 256)
                .scaleEffect(size / 256 * 0.74)
                
            }
            .padding(size * 0.08)
        }
    }
}
