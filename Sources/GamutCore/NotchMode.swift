/// What the notch shows, mirroring Dynamic Island states.
public enum NotchMode: Hashable, Sendable {
    /// Nothing outside the hardware notch: Gamut looks like it isn't running.
    case hidden
    /// Nothing is playing and nothing needs the user: the notch ears keep the agent counts.
    case status
    /// Music is playing: artwork and waveform on the notch ears, with any agent signal as a badge.
    case compact
    /// Pointer over the live activity: full player controls.
    case expanded
    /// Agents panel opened with a double tap of ⌘.
    case agents
    /// An agent needs permission or an answer: the island blinks until the user looks.
    case attention
    /// A task just finished: a checkmark for a moment.
    case done
    /// Pointer over a permission request: what the agent asks for, with allow and deny.
    case permission
    /// A dictation app is recording: the island opens downward to say it is listening.
    case dictating

    /// Whether the panel takes clicks. The window is as large as the biggest mode and mostly
    /// transparent, so it only does while the pointer is over the visible island; anywhere else
    /// clicks must reach the apps underneath.
    public func capturesClicks(pointerOverIsland: Bool) -> Bool {
        pointerOverIsland && [.expanded, .agents, .attention, .permission].contains(self)
    }

    /// What a display the pointer is not on shows. The open states (player, panel, permission)
    /// belong to the display being used; the others show what that display would at rest.
    public func shown(onActiveDisplay active: Bool, resting: NotchMode) -> NotchMode {
        active || ![.expanded, .agents, .permission].contains(self) ? self : resting
    }

    public static func resolve(
        current: NotchMode, isPlaying: Bool, hasTrack: Bool, isHovering: Bool,
        agentsOpen: Bool, signal: AttentionTracker.Signal? = nil, showStatus: Bool = false,
        dictating: Bool = false
    ) -> NotchMode {
        if agentsOpen { return .agents }
        if dictating { return .dictating }
        if isHovering, case .needsYou(let session) = signal, session.permission != nil,
            [.attention, .compact, .expanded, .permission].contains(current)
        {
            return .permission
        }
        // Hover only grows an activity that is already visible, and keeps it open after a pause
        // so the user can press play again.
        if isHovering, hasTrack, current == .compact || current == .expanded {
            return .expanded
        }
        // Signals are small enough to ride on the playing activity instead of replacing it.
        if isPlaying { return .compact }
        switch signal {
        case .needsYou: return .attention
        case .done: return .done
        case nil: return showStatus ? .status : .hidden
        }
    }
}
