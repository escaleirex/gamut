import Foundation

/// The motion of word-synced lyrics, as Apple Music shows it: the word being sung floats up on a
/// spring, and long words swell, glow and light their letters one after another.
public enum KaraokeMotion {
    /// How far a sung word floats, as a fraction of the font size.
    public static let liftEm = 0.06
    /// When the float has settled, in seconds after the word starts.
    public static let liftSeconds = 1.4
    /// Words sung for at least this long get the swell and the glow.
    public static let longWord: TimeInterval = 1
    /// Only words of 2 to 7 letters: a longer one swelling as a whole looks off.
    public static let longWordLetters = 2...7

    private static let omega = 3.65
    private static let damping = 0.9

    /// 0 before the word starts, 1 once it has settled. A damped spring: slow at first, about
    /// half way at 0.45 s, and it never overshoots within `liftSeconds`.
    public static func lift(since elapsed: TimeInterval) -> Double {
        guard elapsed > 0 else { return 0 }
        guard elapsed < liftSeconds else { return 1 }
        return spring(elapsed) / spring(liftSeconds)
    }

    private static func spring(_ t: Double) -> Double {
        let decay = damping * omega
        let damped = omega * (1 - damping * damping).squareRoot()
        return 1 - exp(-decay * t) * (cos(damped * t) + decay / damped * sin(damped * t))
    }

    public struct Emphasis: Equatable, Sendable {
        /// 1 = normal size.
        public let scale: Double
        /// Glow opacity, 0...1.
        public let glow: Double
        /// Extra float on top of the spring, 0...1.
        public let extraLift: Double

        public static let none = Emphasis(scale: 1, glow: 0, extraLift: 0)
    }

    /// Whether a word is long and short enough for the swell.
    public static func isEmphasised(text: String, duration: TimeInterval) -> Bool {
        let letters = text.filter(\.isLetter).count
        return duration >= longWord && longWordLetters.contains(letters)
    }

    /// The swell of one letter: letter `glyph` of `count` starts a step after the one before it,
    /// and the last one finishes with the word. `elapsed` counts from the start of the word.
    public static func emphasis(
        duration: TimeInterval, glyph: Int, of count: Int, elapsed: TimeInterval
    ) -> Emphasis {
        guard duration > 0, count > 0 else { return .none }
        let steps = Double(max(count - 1, 0))
        let step = steps > 0 ? duration * min(0.125, 0.5 / steps) : 0
        let begin = Double(min(max(glyph, 0), count - 1)) * step
        let length = duration - step * steps
        let x = (elapsed - begin) / length
        guard x > 0, x < 1 else { return .none }
        let peak = min(0.07, 0.02 + 0.011 * duration)
        return Emphasis(
            scale: 1 + peak * smooth(0, 0.55, x) * (1 - smooth(0.7, 1, x)),
            glow: 0.55 * smooth(0.05, 0.8, x) * (1 - smooth(0.85, 1, x)),
            extraLift: sin(.pi * x))
    }

    private static func smooth(_ low: Double, _ high: Double, _ value: Double) -> Double {
        let k = min(1, max(0, (value - low) / (high - low)))
        return k * k * (3 - 2 * k)
    }
}
