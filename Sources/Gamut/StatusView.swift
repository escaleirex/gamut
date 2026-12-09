import GamutCore
import SwiftUI

/// The island at rest: what the agents are doing on the left ear, and how much of the
/// account's 5-hour limit is used on the right. Hovering it opens the agents panel (see
/// `AppDelegate.tick`).
struct StatusView: View {
    let model: NotchModel

    private var sessions: [AgentSession] { model.sessions }
    private var working: Int { sessions.filter { $0.activity.isWorking }.count }
    private var waiting: Int { model.waitingCount }
    /// Sessions that have nothing left to do: finished, or idle until the user comes back.
    private var done: Int {
        sessions.filter { $0.activity == .idle || $0.activity == .finished }.count
    }

    var body: some View {
        HStack(spacing: 0) {
            // Counts are agent details too, so privacy mode shows only that the island is alive.
            if model.settings.privacyMode {
                Circle().fill(.white.opacity(0.3)).frame(width: 5, height: 5)
                    .frame(width: NotchLayout.statusEarWidth)
                Spacer()
            } else {
                HStack(spacing: 6) {
                    badge(working, color: Color(hex: 0x4ADE80), symbol: "circle.fill", size: 5)
                        .help("Working")
                    if waiting > 0 {
                        badge(
                            waiting, color: Color(hex: 0xF59E0B),
                            symbol: "exclamationmark.triangle.fill", size: 8
                        )
                        .help("Waiting for you")
                    }
                    if done > 0 {
                        badge(done, color: .white.opacity(0.55), symbol: "checkmark", size: 8)
                            .help("Done")
                    }
                }
                .padding(.leading, 10)
                .frame(width: NotchLayout.statusEarWidth, alignment: .leading)
                Spacer(minLength: 0)
                ring
                    .padding(.trailing, 10)
                    .frame(width: NotchLayout.statusEarWidth, alignment: .trailing)
            }
        }
        .frame(height: model.geometry.notch.height)
    }

    @ViewBuilder private var ring: some View {
        if let ring = model.statusRing {
            let used = ring.window.used(at: Date())
            HStack(spacing: 4) {
                Text(used.formatted(.percent.precision(.fractionLength(0))))
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.9))
                UsageRing(used: used, tint: ring.instance.tint)
            }
            .help("\(ring.instance.name): \(ring.window.title) limit")
        }
    }

    /// An idle count stays muted so a quiet island reads as quiet.
    private func badge(_ count: Int, color: Color, symbol: String, size: CGFloat) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(count > 0 ? color : .white.opacity(0.25))
            Text("\(count)")
                .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                .fixedSize()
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
        .frame(width: 14, height: 14)
    }

    private var color: Color {
        switch used {
        case 0.9...: Color(hex: 0xF87171)
        case 0.7...: Color(hex: 0xF5B544)
        default: tint
        }
    }
}
