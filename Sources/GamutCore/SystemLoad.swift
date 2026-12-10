import Foundation

/// Cumulative CPU ticks; the load between two samples is the busy share of the ticks between.
public struct CPUTicks: Equatable, Sendable {
    public var busy: UInt64
    public var idle: UInt64

    public init(busy: UInt64, idle: UInt64) {
        self.busy = busy
        self.idle = idle
    }

    /// 0...1 between two samples; zero when no ticks passed.
    public func load(since previous: CPUTicks) -> Double {
        let busy = busy &- previous.busy
        let idle = idle &- previous.idle
        let total = busy &+ idle
        return total == 0 ? 0 : Double(busy) / Double(total)
    }
}

/// The last minute of CPU load for the sparkline, oldest first.
public struct LoadHistory: Equatable, Sendable {
    public static let capacity = 60
    public private(set) var values: [Double] = []

    public init() {}

    public mutating func add(_ value: Double) {
        values.append(min(1, max(0, value)))
        if values.count > Self.capacity { values.removeFirst(values.count - Self.capacity) }
    }
}
