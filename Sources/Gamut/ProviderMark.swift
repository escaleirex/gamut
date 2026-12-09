import GamutCore
import SwiftUI

/// The logo of the provider behind an account, tinted with the color the user gave it. Drawn
/// here because SF Symbols carry no brand marks; the shapes are simplified on purpose.
struct ProviderMark: View {
    let driver: String
    var tint: Color?
    var size: CGFloat = 12

    var body: some View {
        mark.frame(width: size, height: size)
    }

    @ViewBuilder private var mark: some View {
        switch driver {
        case "claudeAgent":
            // Claude's burst: eight rays around a center.
            Canvas { context, canvas in
                let center = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
                for ray in 0..<8 {
                    var path = Path()
                    path.move(to: CGPoint(x: center.x, y: center.y - canvas.height * 0.12))
                    path.addLine(to: CGPoint(x: center.x, y: center.y - canvas.height * 0.48))
                    let turn = CGAffineTransform(translationX: center.x, y: center.y)
                        .rotated(by: Double(ray) * .pi / 4)
                        .translatedBy(x: -center.x, y: -center.y)
                    context.stroke(
                        path.applying(turn), with: .color(color),
                        style: StrokeStyle(lineWidth: canvas.width * 0.16, lineCap: .round))
                }
            }
        case "codex":
            Image(systemName: "hexagon").font(.system(size: size, weight: .semibold))
                .foregroundStyle(color)
        case "antigravity":
            Image(systemName: "sparkle").font(.system(size: size, weight: .semibold))
                .foregroundStyle(color)
        case "cursor":
            Image(systemName: "cursorarrow").font(.system(size: size, weight: .semibold))
                .foregroundStyle(color)
        default:
            Image(systemName: "cpu").font(.system(size: size, weight: .semibold))
                .foregroundStyle(color)
        }
    }

    private var color: Color { tint ?? Self.brand(driver) }

    /// The provider's own color, used when the user hasn't picked one.
    static func brand(_ driver: String) -> Color {
        switch driver {
        case "claudeAgent": Color(hex: 0xD97757)
        case "codex": Color(hex: 0x10A37F)
        case "antigravity": Color(hex: 0x4285F4)
        default: .white.opacity(0.6)
        }
    }
}

extension ProviderInstance {
    var tint: Color { accentRGB.map { Color(hex: $0) } ?? ProviderMark.brand(driver) }
}
