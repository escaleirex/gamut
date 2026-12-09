import Foundation

/// A timer that counts down from a chosen length, can pause, and reports what is left at any
/// moment, so a view can draw it without a ticking model.
public struct Countdown: Equatable, Sendable {
    public private(set) var length: TimeInterval
    private var endsAt: Date?
    private var pausedLeft: TimeInterval?

    public init() { length = 0 }

    public var isIdle: Bool { endsAt == nil && pausedLeft == nil }
    public var isPaused: Bool { pausedLeft != nil }

    public mutating func start(_ seconds: TimeInterval, now: Date) {
        length = seconds
        endsAt = now.addingTimeInterval(seconds)
        pausedLeft = nil
    }

    public mutating func pause(now: Date) {
        guard let left = remaining(at: now), !isPaused else { return }
        pausedLeft = left
        endsAt = nil
    }

    public mutating func resume(now: Date) {
        guard let left = pausedLeft else { return }
        endsAt = now.addingTimeInterval(left)
        pausedLeft = nil
    }

    public mutating func reset() {
        endsAt = nil
        pausedLeft = nil
    }

    /// Nil while idle; zero once it has run out.
    public func remaining(at now: Date) -> TimeInterval? {
        if let pausedLeft { return pausedLeft }
        guard let endsAt else { return nil }
        return max(0, endsAt.timeIntervalSince(now))
    }

    public func hasFinished(at now: Date) -> Bool { remaining(at: now) == 0 }

    /// `m:ss`, or `h:mm:ss` from an hour up; `--:--` while idle.
    public static func format(_ seconds: TimeInterval?) -> String {
        guard let seconds else { return "--:--" }
        let total = Int(seconds.rounded(.up))
        let (h, m, s) = (total / 3600, total % 3600 / 60, total % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}
