import Foundation

/// What the Mac's battery reports; the System card shows it where there is one.
public struct BatteryState: Equatable, Sendable {
    public var level: Double
    public var charging: Bool
    /// Minutes to full while charging, to empty on battery; nil while macOS is still working it out.
    public var minutes: Int?

    public init(level: Double, charging: Bool, minutes: Int? = nil) {
        self.level = level
        self.charging = charging
        self.minutes = minutes
    }

    /// "Charging · 1h 12m to full", "2h 40m left", or just the state.
    public var detail: String {
        guard let minutes, minutes > 0 else { return charging ? "Charging" : "On battery" }
        let time = minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
        return charging ? "\(time) to full" : "\(time) left"
    }
}
