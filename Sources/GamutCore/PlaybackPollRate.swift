import Foundation

public enum PlaybackPollRate: Equatable, Sendable {
    case pausedNativePlayer
    case extraSources
    /// Cider sends no notifications, so its seeks, pauses and track changes are only seen by asking.
    case cider

    public var interval: TimeInterval {
        switch self {
        case .pausedNativePlayer: 3
        case .extraSources: 6
        case .cider: 2
        }
    }

    public static func resolve(
        nativePlaying: Bool, nativePaused: Bool, extraSourcesRunning: Bool,
        ciderRunning: Bool = false
    ) -> Self? {
        if ciderRunning { return .cider }
        if nativePlaying { return nil }
        if nativePaused { return .pausedNativePlayer }
        return extraSourcesRunning ? .extraSources : nil
    }
}
