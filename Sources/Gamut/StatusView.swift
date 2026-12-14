import GamutCore
import SwiftUI

/// The island at rest: what the agents are doing on the left ear, and how much of the
/// account's 5-hour limit is used on the right. Hovering it opens the agents panel (see
/// `AppDelegate.tick`).
struct StatusView: View {
    let model: NotchModel
    @Environment(\.notchGeometry) private var geometry

    var body: some View {
        Group {
            if geometry.hasHardwareNotch {
                HStack(spacing: 0) {
                    // Counts are agent details too, so privacy mode shows only that the island is alive.
                    if model.settings.privacyMode {
                        Circle().fill(.white.opacity(0.3)).frame(width: 5, height: 5)
                            .frame(width: model.statusEarWidth)
                        Spacer()
                    } else {
                        AgentCounts(model: model)
                            .padding(.leading, 10)
                            .frame(width: model.statusEarWidth, alignment: .leading)
                        Spacer(minLength: 0)
                        LimitGauge(model: model)
                            .padding(.trailing, 10)
                            .frame(width: model.statusEarWidth, alignment: .trailing)
                    }
                }
            } else if model.settings.privacyMode {
                Circle().fill(.white.opacity(0.3)).frame(width: 5, height: 5)
            } else {
                HStack(spacing: 14) {
                    AgentCounts(model: model)
                    if model.statusRing != nil { LimitGauge(model: model) }
                }
                .padding(.horizontal, 12)
            }
        }
        .frame(height: geometry.notch.height)
    }
}

/// Working, waiting and done counts, in T3 Code's colours.
struct AgentCounts: View {
    let model: NotchModel

    var body: some View {
        HStack(spacing: 6) {
            badge(model.workingCount, color: T3Status.working, symbol: "circle.fill", size: 5)
                .help("Working")
            if model.waitingCount > 0 {
                badge(
                    model.waitingCount, color: T3Status.waiting,
                    symbol: "exclamationmark.triangle.fill", size: 8
                )
                .help("Waiting for you")
            }
            if model.doneCount > 0 {
                badge(
                    model.doneCount, color: T3Status.done, symbol: "checkmark.circle.fill", size: 8
                )
                .help("Done")
            }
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

/// How much of the chosen account's 5-hour limit is left: the percentage and a ring.
struct LimitGauge: View {
    let model: NotchModel

    var body: some View {
        if let ring = model.statusRing {
            let left = ring.window.remaining(at: Date())
            HStack(spacing: 4) {
                Text(left.formatted(.percent.precision(.fractionLength(0))))
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .fixedSize()
                    .foregroundStyle(.white.opacity(0.9))
                UsageRing(left: left, tint: ring.instance.tint)
            }
            .help("\(ring.instance.name): \(ring.window.title) limit")
        }
    }
}

/// A thin ring that empties as the limit is used up.
struct UsageRing: View {
    let left: Double
    let tint: Color

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.15), lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: max(left, 0.001))
                .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 14, height: 14)
    }

    private var color: Color {
        switch left {
        case ...0.1: Color(hex: 0xF87171)
        case ...0.3: Color(hex: 0xF5B544)
        default: tint
        }
    }
}
