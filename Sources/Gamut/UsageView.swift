import GamutCore
import SwiftUI

/// How much of each subscription's limits is used, the way the provider last reported it.
struct UsageView: View {
    let accounts: [AccountUsage]
    let instances: [String: ProviderInstance]

    var body: some View {
        if accounts.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "gauge.with.dots.needle.0percent")
                    .font(.system(size: 22))
                Text("No usage reported yet")
                    .font(.system(size: 13, weight: .semibold))
                Text(
                    "Limits come from T3 Code's logs, so they appear after a Claude thread runs there."
                )
                .font(.system(size: 11))
                .multilineTextAlignment(.center)
            }
            .foregroundStyle(.white.opacity(0.5))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ViewThatFits(in: .vertical) {
                cards.frame(maxHeight: .infinity, alignment: .top)
                ScrollView { cards }.scrollIndicators(.never)
            }
        }
    }
}

extension UsageView {
    fileprivate var cards: some View {
        VStack(spacing: 10) {
            ForEach(accounts) {
                AccountCard(account: $0, instance: T3Providers.instance($0.id, in: instances))
            }
        }
    }
}

private struct AccountCard: View {
    let account: AccountUsage
    let instance: ProviderInstance

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ProviderMark(driver: instance.driver, tint: instance.tint, size: 14)
                Text(instance.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text("as of \(account.asOf.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.4))
                    .help(
                        "The provider reports limits with each reply, so this is when the last one arrived"
                    )
            }
            if account.windows.isEmpty {
                Text("No report yet: it appears after a thread on this account runs in T3 Code.")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.4))
            }
            HStack(alignment: .top, spacing: 18) {
                ForEach(account.windows, id: \.key) { WindowMeter(window: $0, tint: instance.tint) }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.06)))
    }
}

private struct WindowMeter: View {
    let window: UsageWindow
    let tint: Color

    var body: some View {
        // A report is a snapshot: re-read the clock every minute so a reset shows when it comes.
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            let left = window.remaining(at: timeline.date)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(window.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Text(left.formatted(.percent.precision(.fractionLength(0))))
                        .font(.system(size: 20, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                    Text("left")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.4))
                }
                GeometryReader { proxy in
                    Capsule().fill(.white.opacity(0.1))
                        .overlay(alignment: .leading) {
                            Capsule().fill(color(for: left))
                                .frame(width: max(left > 0 ? 6 : 0, proxy.size.width * left))
                        }
                }
                .frame(height: 6)
                Text(resetText(at: timeline.date))
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func color(for left: Double) -> Color {
        switch left {
        case ...0.1: Color(hex: 0xF87171)
        case ...0.3: Color(hex: 0xF5B544)
        default: tint
        }
    }

    private func resetText(at now: Date) -> String {
        if window.isExpired(at: now) { return "Reset: a new window starts with your next prompt" }
        let remaining = window.resetsAt.timeIntervalSince(now)
        guard remaining >= 86_400 else {
            let minutes = Int(remaining / 60)
            return minutes >= 60
                ? "Resets in \(minutes / 60)h \(minutes % 60)m" : "Resets in \(minutes)m"
        }
        return
            "Resets \(window.resetsAt.formatted(.dateTime.weekday(.abbreviated).hour().minute()))"
    }
}
