import CoreGraphics

/// How tall the sessions list wants its island, so a short list is not a tall black box and a
/// long one stops at a limit and scrolls.
public enum AgentsLayout {
    public static let minHeight: CGFloat = 150
    public static let maxHeight: CGFloat = 440
    static let filterBar: CGFloat = 22
    public static let gap: CGFloat = 10
    static let sectionHeader: CGFloat = 18
    static let row: CGFloat = 46
    static let rowGap: CGFloat = 6
    public static let sectionGap: CGFloat = 14
    public static let settled: CGFloat = 14
    /// The panel's own padding above and below the list.
    static let padding: CGFloat = 24

    /// `sectionRows` is the number of rows in each section; `settled` is the "Settled" line.
    public static func bodyHeight(sectionRows: [Int], settled: Bool) -> CGFloat {
        var height = filterBar + gap + padding
        height += sectionRows.reduce(0) { $0 + sectionHeader + CGFloat($1) * (row + rowGap) }
        height += CGFloat(max(sectionRows.count - 1, 0)) * sectionGap
        if settled { height += sectionGap + self.settled }
        return min(max(height, minHeight), maxHeight)
    }
}
