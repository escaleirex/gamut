import CoreGraphics

/// How wide each ear of the resting island must be to fit its content. Estimates, not
/// measurements: the pill is clipped, so they err on the generous side.
public enum StatusLayout {
    public static let minEar: CGFloat = 36

    /// `percent` is nil when no usage ring is shown. Privacy mode shows only a dot.
    public static func earWidth(
        working: Int, waiting: Int, done: Int, percent: Int?, privacy: Bool = false
    ) -> CGFloat {
        if privacy { return minEar }
        func badge(_ count: Int, icon: CGFloat) -> CGFloat {
            icon + 3 + CGFloat(String(count).count) * 7
        }
        var left = badge(working, icon: 5)
        if waiting > 0 { left += 6 + badge(waiting, icon: 8) }
        if done > 0 { left += 6 + badge(done, icon: 8) }
        var right: CGFloat = 0
        if let percent { right = CGFloat(String(percent).count) * 7 + 9 + 4 + 14 }
        return max(minEar, max(left, right) + 20)
    }
}
