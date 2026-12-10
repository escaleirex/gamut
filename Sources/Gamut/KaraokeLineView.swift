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
        if #available(macOS 15, *) {
            // One text drawn glyph by glyph: real kerning and wrapping, one view per line.
            sungText.textRenderer(KaraokeRenderer(position: position, size: size))
        } else {
            glyphViews
        }
    }

    /// The line as one text, each syllable tagged with its timing for the renderer.
    @available(macOS 15, *)
    private var sungText: Text {
        var text = Text(verbatim: "")
        for (index, word) in words.enumerated() {
            let swell = KaraokeMotion.isEmphasised(text: word.text, duration: word.end - word.start)
            let count = word.text.count
            var first = 0
            for token in word.tokens {
                let part = Text(verbatim: token.text).customAttribute(
                    Sung(
                        time: token.time, end: token.end, wordStart: word.start,
                        wordDuration: word.end - word.start, swell: swell, firstGlyph: first,
                        glyphCount: count))
                text = Text("\(text)\(part)")
                first += token.text.count
            }
            if index < words.count - 1 { text = Text("\(text) ") }
        }
        return text
    }

    /// Before macOS 15: a view per letter.
    private var glyphViews: some View {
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

/// A syllable's timing, carried on its run of the text to the renderer.
@available(macOS 15, *)
private struct Sung: TextAttribute {
    let time: TimeInterval
    let end: TimeInterval
    let wordStart: TimeInterval
    let wordDuration: TimeInterval
    let swell: Bool
    /// Where the syllable's letters start in its word, and how many letters the word has.
    let firstGlyph: Int
    let glyphCount: Int
}

/// Lights each letter as its syllable is sung, floats the word up as it starts, and swells and
/// glows the letters of a long word one after another.
@available(macOS 15, *)
private struct KaraokeRenderer: TextRenderer {
    let position: TimeInterval
    let size: CGFloat

    /// Room for the lift and the glow outside the text's own bounds.
    var displayPadding: EdgeInsets { EdgeInsets(top: 12, leading: 10, bottom: 10, trailing: 10) }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            for run in line {
                guard let sung = run[Sung.self] else {
                    context.draw(run)
                    continue
                }
                let slices = Array(run)
                let sweep =
                    sung.end > sung.time
                    ? min(max((position - sung.time) / (sung.end - sung.time), 0), 1)
                    : position >= sung.time ? 1 : 0
                let progress = sweep * Double(slices.count)
                let elapsed = position - sung.wordStart
                let lift = KaraokeMotion.lift(since: elapsed)
                for (index, slice) in slices.enumerated() {
                    var glyph = context
                    let fill = min(max(progress - Double(index), 0), 1)
                    let emphasis =
                        sung.swell
                        ? KaraokeMotion.emphasis(
                            duration: sung.wordDuration, glyph: sung.firstGlyph + index,
                            of: sung.glyphCount, elapsed: elapsed)
                        : .none
                    glyph.opacity = 0.3 + 0.7 * fill
                    glyph.translateBy(
                        x: 0, y: -size * KaraokeMotion.liftEm * (lift + emphasis.extraLift))
                    if emphasis.scale != 1 {
                        let bounds = slice.typographicBounds.rect
                        glyph.translateBy(x: bounds.midX, y: bounds.maxY)
                        glyph.scaleBy(x: emphasis.scale, y: emphasis.scale)
                        glyph.translateBy(x: -bounds.midX, y: -bounds.maxY)
                    }
                    if emphasis.glow > 0 {
                        glyph.addFilter(.shadow(color: .white.opacity(emphasis.glow), radius: 8))
                    }
                    glyph.draw(slice)
                }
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
