import GamutCore
import SwiftUI

/// The island at rest: how many agents are running on the left ear, and how much of the account's
/// 5-hour limit is used on the right. Hovering it opens the agents panel (see `AppDelegate.tick`).
struct StatusView: View {
    let model: NotchModel

    private var working: Int { model.sessions.filter { $0.activity.isWorking }.count }

    var body: some View {
        HStack(spacing: 0) {
            // Counts are agent details too, so privacy mode shows only that the island is alive.
            if model.settings.privacyMode {
                Circle().fill(.white.opacity(0.3)).frame(width: 5, height: 5)
                    .frame(width: NotchGeometry.earWidth)
                Spacer()
            } else {
                badge(working, color: Color(hex: 0x4ADE80), symbol: "circle.fill", size: 5)
                    .frame(width: NotchGeometry.earWidth)
                Spacer(minLength: 0)
                if let ring = model.statusRing {
                    UsageRing(used: ring.window.used(at: Date()), tint: ring.instance.tint)
                        .frame(width: NotchGeometry.earWidth)
                        .help(
                            "\(ring.instance.name) 5-hour limit: \(ring.window.used(at: Date()).formatted(.percent.precision(.fractionLength(0))))"
                        )
                } else {
                    Color.clear.frame(width: NotchGeometry.earWidth)
                }
            }
        }
        .frame(height: model.geometry.notch.height)
    }

    /// An idle count stays muted so a quiet island reads as quiet.
    private func badge(_ count: Int, color: Color, symbol: String, size: CGFloat) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(count > 0 ? color : .white.opacity(0.25))
            Text("\(count)")
                .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(count > 0 ? .white.opacity(0.9) : .white.opacity(0.35))
        }
    }
}

/// A thin ring that fills clockwise with the share of a limit used.
struct UsageRing: View {
    let used: Double
    let tint: Color

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.15), lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: max(used, 0.001))
                .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 15, height: 15)
    }

    private var color: Color {
        switch used {
        case 0.9...: Color(hex: 0xF87171)
        case 0.7...: Color(hex: 0xF5B544)
        default: tint
        }
    }
}
