import CoreGraphics
import Foundation

/// How wide each ear of the resting island must be to fit its content. Estimates, not
/// measurements: the pill is clipped, so they err on the generous side.
public enum StatusLayout {
    public static let minEar: CGFloat = 36

    /// Counts of working, waiting and done sessions.
    public static func countsWidth(working: Int, waiting: Int, done: Int) -> CGFloat {
        func badge(_ count: Int, icon: CGFloat) -> CGFloat {
            icon + 3 + CGFloat(String(count).count) * 7
        }
        var width = badge(working, icon: 5)
        if waiting > 0 { width += 6 + badge(waiting, icon: 8) }
        if done > 0 { width += 6 + badge(done, icon: 8) }
        return width
    }

    /// The limit percentage and its ring.
    public static func limitWidth(percent: Int?) -> CGFloat {
        percent.map { CGFloat(String($0).count) * 7 + 9 + 4 + 14 } ?? 0
    }

    /// `percent` is nil when no usage ring is shown. Privacy mode shows only a dot.
    public static func earWidth(
        working: Int, waiting: Int, done: Int, percent: Int?, privacy: Bool = false
    ) -> CGFloat {
        if privacy { return minEar }
        let counts = countsWidth(working: working, waiting: waiting, done: done)
        return max(minEar, max(counts, limitWidth(percent: percent)) + 20)
    }

    /// Total width of the resting pill on a display without a hardware notch: sized tightly to the
    /// counts and limit gauge instead of leaving a fake notch gap in the middle.
    public static func statusPillWidth(
        working: Int, waiting: Int, done: Int, percent: Int?, privacy: Bool = false
    ) -> CGFloat {
        if privacy { return 44 }
        let counts = countsWidth(working: working, waiting: waiting, done: done)
        let limit = limitWidth(percent: percent)
        let gap: CGFloat = limit > 0 ? 14 : 0
        return max(56, counts + gap + limit + 44)
    }

    /// Total width of the compact music pill on a display without a hardware notch.
    public static func compactPillWidth(
        agentsActive: Bool, working: Int, waiting: Int, done: Int, percent: Int?,
        hasSignal: Bool = false, privacy: Bool = false
    ) -> CGFloat {
        guard agentsActive, !privacy else { return 96 }
        let counts = countsWidth(working: working, waiting: waiting, done: done)
        let limit = limitWidth(percent: percent)
        let music: CGFloat = 22 + 8 + 18  // artwork + gap + waveform
        let signal: CGFloat = hasSignal ? 18 : 0
        let limitPart: CGFloat = limit > 0 ? 8 + limit : 0
        return music + 16 + signal + counts + limitPart + 40
    }

    /// Whether agents deserve room on the island: one is working or waiting, or one was active
    /// recently. Once everything has been quiet for a while (or T3 Code isn't running, so there
    /// are no sessions) the island goes back to showing only the music.
    public static func agentsActive(
        working: Bool, waiting: Bool, lastActivity: Date?, now: Date,
        quietAfter: TimeInterval = 600
    ) -> Bool {
        if working || waiting { return true }
        guard let lastActivity else { return false }
        return now.timeIntervalSince(lastActivity) < quietAfter
    }
}
