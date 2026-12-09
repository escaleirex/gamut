import Foundation

/// Tells a deliberate hover from a pointer passing over the island on its way to the menu bar.
public struct HoverDwell: Sendable {
    public static let delay: TimeInterval = 0.35
    private var since: Date?
    private var fired = false

    public init() {}

    /// True once the pointer has stayed inside for `delay`; it fires once per visit.
    public mutating func update(isInside: Bool, now: Date) -> Bool {
        guard isInside else {
            since = nil
            fired = false
            return false
        }
        let start = since ?? now
        since = start
        guard !fired, now.timeIntervalSince(start) >= Self.delay else { return false }
        fired = true
        return true
    }
}
