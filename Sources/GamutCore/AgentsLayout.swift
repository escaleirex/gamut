import CoreGraphics

/// How tall the sessions list wants its island, so a short list is not a tall black box and a
/// long one stops at a limit and scrolls. An empty list is only its filter bar.
public enum AgentsLayout {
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
        return min(height, maxHeight)
    }

    // MARK: Other tabs

    /// What the other tabs need below the notch, measured from their views: they grow with their
    /// content up to `maxHeight`, and never shrink below what keeps them readable.
    public static func usageHeight(windowCounts: [Int]) -> CGFloat {
        guard !windowCounts.isEmpty else { return 150 }
        let cards: CGFloat = windowCounts.reduce(CGFloat(0)) { $0 + ($1 == 0 ? 60 : 113) }
        let gaps = CGFloat(windowCounts.count - 1) * 10
        let height: CGFloat = 8 + cards + gaps + 24
        return min(max(height, 150), maxHeight)
    }

    /// The clipboard is one row of cards, so it only needs room for the empty note or the row.
    public static func clipboardHeight(items: Int) -> CGFloat {
        items == 0 ? 150 : 208
    }

    public static func filesHeight(staged: Int) -> CGFloat {
        let rows = CGFloat((staged + 4) / 5)
        return min(max(rows * 84 + 54, 200), maxHeight)
    }
}
