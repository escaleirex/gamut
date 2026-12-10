import GamutCore
import SwiftUI

/// The line being sung, lit letter by letter: the word floats up as it starts, and the letters
/// of a long word swell and glow one after another. The font comes from the environment.
struct KaraokeLineView: View {
    let line: Lyrics.Line
    let position: TimeInterval
    let size: CGFloat

    /// Syllables that touch form one word; CJK text has no spaces, so each token stands alone.
    private struct Word {
        var tokens: [Lyrics.Word]
        var start: TimeInterval { tokens[0].time }
        var end: TimeInterval { tokens[tokens.count - 1].end }
        var text: String { tokens.map(\.text).joined() }
    }

    private var words: [Word] {
        var result: [Word] = []
        var open = false
        for token in line.words {
            if open {
                result[result.count - 1].tokens.append(token)
            } else {
                result.append(Word(tokens: [token]))
            }
            open = !token.spaceAfter && !token.text.unicodeScalars.contains { $0.value >= 0x3000 }
        }
        return result
    }

    var body: some View {
        FlowLayout(spacing: size * 0.28, rowSpacing: 2) {
            ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                wordView(word)
            }
        }
    }

    private func wordView(_ word: Word) -> some View {
        let elapsed = position - word.start
        let duration = word.end - word.start
        let lift = KaraokeMotion.lift(since: elapsed)
        let swell = KaraokeMotion.isEmphasised(text: word.text, duration: duration)
        let glyphs = glyphs(of: word)
        return HStack(spacing: 0) {
            ForEach(Array(glyphs.enumerated()), id: \.offset) { index, glyph in
                let emphasis =
                    swell
                    ? KaraokeMotion.emphasis(
                        duration: duration, glyph: index, of: glyphs.count, elapsed: elapsed)
                    : .none
                Text(String(glyph.character))
                    .foregroundStyle(.white.opacity(0.3 + 0.7 * glyph.fill))
                    .scaleEffect(emphasis.scale, anchor: .bottom)
                    .shadow(color: .white.opacity(emphasis.glow), radius: emphasis.glow > 0 ? 8 : 0)
                    .offset(y: -size * KaraokeMotion.liftEm * (lift + emphasis.extraLift))
            }
        }
    }

    /// Each letter with how much of it has been sung: the syllable's progress sweeps across
    /// its letters.
    private func glyphs(of word: Word) -> [(character: Character, fill: Double)] {
        word.tokens.flatMap { token -> [(character: Character, fill: Double)] in
            let characters = Array(token.text)
            let progress = token.progress(at: position) * Double(characters.count)
            return characters.enumerated().map { index, character in
                (character, min(max(progress - Double(index), 0), 1))
            }
        }
    }
}

/// Left-aligned words that wrap onto the next row when the line is too wide.
struct FlowLayout: Layout {
    var spacing: CGFloat
    var rowSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews).size
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let frames = arrange(width: bounds.width, subviews).frames
        for (subview, frame) in zip(subviews, frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size))
        }
    }

    private func arrange(width: CGFloat, _ subviews: Subviews) -> (
        frames: [CGRect], size: CGSize
    ) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + rowSpacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxX = max(maxX, x - spacing)
        }
        return (frames, CGSize(width: maxX, height: y + rowHeight))
    }
}
