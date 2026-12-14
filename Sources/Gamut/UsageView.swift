import GamutCore
import SwiftUI

/// How much of each subscription's limits is used, the way the provider last reported it.
struct UsageView: View {
    let accounts: [UsageAccount]
    var connected: Bool = true
    var connect: (() -> Void)?
    @Environment(\.stillRender) private var still

    var body: some View {
        if accounts.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "gauge.with.dots.needle.0percent")
                    .font(.system(size: 22))
                Text("No usage reported yet")
                    .font(.system(size: 13, weight: .semibold))
                Text(
                    "Limits come from T3 Code's logs and local provider CLIs, so they appear once an account is active."
                )
                .font(.system(size: 11))
                .multilineTextAlignment(.center)
            }
            .foregroundStyle(.white.opacity(0.5))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if still {
            Color.clear
                .overlay(alignment: .top) { cards }
                .clipped()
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
        VStack(spacing: 8) {
            ForEach(accounts) { AccountCard(account: $0) }
            if !connected, let connect {
                HStack(spacing: 8) {
                    Image(systemName: "desktopcomputer")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.45))
                    Text("Connect to T3 Code to also list accounts on linked computers.")
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5))
                    Spacer()
                    Button("Connect", action: connect)
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(.white.opacity(0.14)))
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .glassSurface(
                    RoundedRectangle(cornerRadius: 12, style: .continuous), fallback: 0.04)
            }
        }
    }
}

private struct AccountCard: View {
    let account: UsageAccount

    private var instance: ProviderInstance { account.instance }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                ProviderMark(driver: instance.driver, tint: instance.tint, size: 14)
                Text(instance.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                ForEach(account.remoteEnvironments, id: \.self) { environment in
                    Text(account.isLocal ? "+ \(environment)" : environment)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(.white.opacity(0.08)))
                        .help(
                            account.isLocal
                                ? "Also active on \(environment)"
                                : "Active on \(environment)"
                        )
                }
                Spacer()
                if !account.windows.isEmpty, account.asOf > .distantPast {
                    Text("as of \(account.asOf.formatted(date: .omitted, time: .shortened))")
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.4))
                        .help(
                            "When the provider last reported these limits"
                        )
                }
            }
            if account.windows.isEmpty {
                Text(emptyMessage)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.4))
            } else {
                let sections = groupedWindows
                if sections.count == 1 && sections[0].name == nil {
                    HStack(alignment: .top, spacing: 18) {
                        ForEach(sections[0].windows, id: \.key) {
                            WindowMeter(window: $0, tint: instance.tint)
                        }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(sections, id: \.id) { section in
                            VStack(alignment: .leading, spacing: 6) {
                                if let name = section.name {
                                    Text(name)
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundStyle(.white.opacity(0.45))
                                }
                                HStack(alignment: .top, spacing: 18) {
                                    ForEach(section.windows, id: \.key) {
                                        WindowMeter(window: $0, tint: instance.tint)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .glassSurface(RoundedRectangle(cornerRadius: 14, style: .continuous), fallback: 0.06)
    }

    private var emptyMessage: String {
        if !account.isLocal {
            return
                "Limits aren't available from linked computers yet (T3 Code doesn't expose them over MCP)."
        }
        switch instance.driver {
        case "codex":
            return "No report yet: sign in to Codex CLI to read limits."
        case "antigravity":
            return "No report yet: sign in to Antigravity CLI (agy) to read limits."
        default:
            return "No report yet: it appears after a thread on this account runs in T3 Code."
        }
    }

    private var groupedWindows: [(id: String, name: String?, windows: [UsageWindow])] {
        var order: [String] = []
        var byKey: [String: (name: String?, windows: [UsageWindow])] = [:]
        for window in account.windows {
            let key = window.group ?? ""
            if byKey[key] == nil {
                order.append(key)
                byKey[key] = (window.group, [])
            }
            byKey[key]?.windows.append(window)
        }
        return order.compactMap { key in
            byKey[key].map { (id: key, name: $0.name, windows: $0.windows) }
        }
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
        guard let resetsAt = window.resetsAt else {
            return window.remaining(at: now) >= 0.999 ? "Full" : "No reset scheduled"
        }
        if window.isExpired(at: now) { return "Reset: a new window starts with your next prompt" }
        let remaining = resetsAt.timeIntervalSince(now)
        guard remaining >= 86_400 else {
            let minutes = Int(remaining / 60)
            return minutes >= 60
                ? "Resets in \(minutes / 60)h \(minutes % 60)m" : "Resets in \(minutes)m"
        }
        return
            "Resets \(resetsAt.formatted(.dateTime.weekday(.abbreviated).hour().minute()))"
    }
}
