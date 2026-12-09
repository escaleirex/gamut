import SpectrumCore
import SwiftUI

/// The island at rest: how many agents are running on the left ear, how many wait for the user
/// on the right. Hovering it opens the agents panel (see `AppDelegate.tick`).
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
                if model.waitingCount > 0 {
                    badge(
                        model.waitingCount, color: Color(hex: 0xF59E0B),
                        symbol: "exclamationmark.triangle.fill", size: 8
                    )
                    .frame(width: NotchGeometry.earWidth)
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
