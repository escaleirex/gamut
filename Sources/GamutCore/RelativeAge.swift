import Foundation

/// "now", "5m", "3h", "2d": how long ago, the way a sidebar row says it.
public enum RelativeAge {
    public static func short(since date: Date, now: Date = Date()) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        switch seconds {
        case ..<60: return "now"
        case ..<3600: return "\(Int(seconds / 60))m"
        case ..<86400: return "\(Int(seconds / 3600))h"
        case ..<(86400 * 30): return "\(Int(seconds / 86400))d"
        default: return "\(Int(seconds / (86400 * 30)))mo"
        }
    }
}
