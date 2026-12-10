import Foundation

/// A card the home page can show.
public enum HomeWidget: String, Codable, CaseIterable, Sendable {
    case weather, calendar, timer, system

    public var title: String {
        switch self {
        case .weather: "Weather"
        case .calendar: "Calendar"
        case .timer: "Timer"
        case .system: "System"
        }
    }

    public var symbol: String {
        switch self {
        case .weather: "cloud.sun"
        case .calendar: "calendar"
        case .timer: "timer"
        case .system: "gauge.with.dots.needle.50percent"
        }
    }
}

/// One card on the home page. A tall card has a column to itself; two short ones share one.
public struct HomeTile: Codable, Hashable, Sendable {
    public var widget: HomeWidget
    public var tall: Bool

    public init(_ widget: HomeWidget, tall: Bool) {
        self.widget = widget
        self.tall = tall
    }
}

public enum HomeLayout {
    public static let standard = [
        HomeTile(.weather, tall: true), HomeTile(.calendar, tall: false),
        HomeTile(.timer, tall: false), HomeTile(.system, tall: true),
    ]

    /// The cards in columns, left to right: tall cards alone, short ones in pairs.
    public static func columns(_ tiles: [HomeTile]) -> [[HomeTile]] {
        var columns: [[HomeTile]] = []
        for tile in tiles {
            if !tile.tall, let last = columns.last, last.count == 1, !last[0].tall {
                columns[columns.count - 1].append(tile)
            } else {
                columns.append([tile])
            }
        }
        return columns
    }

    /// `widget` moved to where `target` is: dragged forward it lands after it, backward before.
    public static func moving(_ widget: HomeWidget, to target: HomeWidget, in tiles: [HomeTile])
        -> [HomeTile]
    {
        guard let from = tiles.firstIndex(where: { $0.widget == widget }),
            let to = tiles.firstIndex(where: { $0.widget == target }), from != to
        else { return tiles }
        var tiles = tiles
        tiles.insert(tiles.remove(at: from), at: to)
        return tiles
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
