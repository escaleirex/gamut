import Foundation

/// A card the home page can show.
public enum HomeWidget: String, Codable, CaseIterable, Sendable {
    case weather, calendar, timer, system, clock, playing, agents, usage, clipboard

    public var title: String {
        switch self {
        case .weather: "Weather"
        case .calendar: "Calendar"
        case .timer: "Timer"
        case .system: "System"
        case .clock: "Clock"
        case .playing: "Playing"
        case .agents: "Agents"
        case .usage: "Usage"
        case .clipboard: "Clipboard"
        }
    }

    public var symbol: String {
        switch self {
        case .weather: "cloud.sun"
        case .calendar: "calendar"
        case .timer: "timer"
        case .system: "gauge.with.dots.needle.50percent"
        case .clock: "clock"
        case .playing: "music.note"
        case .agents: "cpu"
        case .usage: "chart.bar"
        case .clipboard: "doc.on.clipboard"
        }
    }

    /// The size a card gets when it is added, in grid cells.
    public var defaultSize: (columns: Int, rows: Int) {
        switch self {
        case .weather, .system: (1, 2)
        case .calendar, .timer, .clock, .playing, .agents, .usage, .clipboard: (1, 1)
        }
    }
}

/// One card on the home page and how many grid cells it spans. The page is a grid of
/// `HomeLayout.columns` by `HomeLayout.rows`; content inside a card adapts to its span.
public struct HomeTile: Codable, Hashable, Sendable {
    public var widget: HomeWidget
    public var columns: Int
    public var rows: Int

    public init(_ widget: HomeWidget, columns: Int, rows: Int) {
        self.widget = widget
        self.columns = min(max(columns, 1), HomeLayout.columns)
        self.rows = min(max(rows, 1), HomeLayout.rows)
    }

    /// One column wide: a tall card fills the column, a short one shares it.
    public init(_ widget: HomeWidget, tall: Bool) {
        self.init(widget, columns: 1, rows: tall ? 2 : 1)
    }

    private enum CodingKeys: String, CodingKey { case widget, columns, rows, tall }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let widget = try container.decode(HomeWidget.self, forKey: .widget)
        // Layouts saved before cards could be resized only knew tall and short.
        if let columns = try container.decodeIfPresent(Int.self, forKey: .columns),
            let rows = try container.decodeIfPresent(Int.self, forKey: .rows)
        {
            self.init(widget, columns: columns, rows: rows)
        } else {
            self.init(widget, tall: try container.decodeIfPresent(Bool.self, forKey: .tall) ?? true)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(widget, forKey: .widget)
        try container.encode(columns, forKey: .columns)
        try container.encode(rows, forKey: .rows)
    }
}

public enum HomeLayout {
    public static let columns = 3
    public static let rows = 2

    public static let standard = [
        HomeTile(.weather, tall: true), HomeTile(.calendar, tall: false),
        HomeTile(.timer, tall: false), HomeTile(.system, tall: true),
    ]

    /// A card and the grid cell its top left corner sits in.
    public struct Placed: Equatable, Sendable {
        public var tile: HomeTile
        public var column: Int
        public var row: Int
    }

    /// Each card in order takes the first free spot big enough for it, filling column by
    /// column. A card that finds none is left out.
    public static func place(_ tiles: [HomeTile]) -> [Placed] {
        var taken = Set<Int>()
        var placed: [Placed] = []
        for tile in tiles {
            spot: for column in 0...(columns - tile.columns) {
                for row in 0...(rows - tile.rows) {
                    let cells = (column..<column + tile.columns).flatMap { c in
                        (row..<row + tile.rows).map { c * rows + $0 }
                    }
                    guard taken.isDisjoint(with: cells) else { continue }
                    taken.formUnion(cells)
                    placed.append(Placed(tile: tile, column: column, row: row))
                    break spot
                }
            }
        }
        return placed
    }

    public static func fits(_ tiles: [HomeTile]) -> Bool { place(tiles).count == tiles.count }

    /// `widget` resized, or the layout as it was when the others would no longer all fit.
    public static func resizing(
        _ widget: HomeWidget, columns: Int, rows: Int, in tiles: [HomeTile]
    ) -> [HomeTile] {
        guard let index = tiles.firstIndex(where: { $0.widget == widget }) else { return tiles }
        var resized = tiles
        resized[index] = HomeTile(widget, columns: columns, rows: rows)
        return fits(resized) ? resized : tiles
    }

    /// `widget` added at its default size, or smaller when that is all the room there is;
    /// unchanged when the page is full.
    public static func adding(_ widget: HomeWidget, to tiles: [HomeTile]) -> [HomeTile] {
        guard !tiles.contains(where: { $0.widget == widget }) else { return tiles }
        let size = widget.defaultSize
        for (columns, rows) in [(size.columns, size.rows), (1, 1)] {
            let added = tiles + [HomeTile(widget, columns: columns, rows: rows)]
            if fits(added) { return added }
        }
        return tiles
    }

    /// `widget` moved to where `target` is: dragged forward it lands after it, backward before.
    public static func moving(_ widget: HomeWidget, to target: HomeWidget, in tiles: [HomeTile])
        -> [HomeTile]
    {
        guard let from = tiles.firstIndex(where: { $0.widget == widget }),
            let to = tiles.firstIndex(where: { $0.widget == target }), from != to
        else { return tiles }
        var moved = tiles
        moved.insert(moved.remove(at: from), at: to)
        return fits(moved) ? moved : tiles
    }
}

/// The days of a month laid out in weeks, as a wall calendar prints them.
public enum MonthGrid {
    /// Day numbers week by week, nil for the blanks before the 1st and after the last day.
    public static func weeks(of date: Date, calendar: Calendar = .current) -> [[Int?]] {
        guard let interval = calendar.dateInterval(of: .month, for: date),
            let days = calendar.range(of: .day, in: .month, for: date)
        else { return [] }
        let weekday = calendar.component(.weekday, from: interval.start)
        let lead = (weekday - calendar.firstWeekday + 7) % 7
        var cells: [Int?] = Array(repeating: nil, count: lead) + days.map { $0 }
        cells += Array(repeating: nil, count: (7 - cells.count % 7) % 7)
        return stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
    }

    /// One- or two-letter weekday names, starting on the calendar's first day of the week.
    public static func weekdaySymbols(calendar: Calendar = .current) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }
}
