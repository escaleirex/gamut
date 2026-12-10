import GamutCore
import SwiftUI

/// The player with the lyrics beside it: the line being sung is large, its neighbours fade.
struct PlayingPageView: View {
    let model: NotchModel
    @State private var clock = SmoothClock()

    var body: some View {
        Group {
            if model.musicBrowserOpen {
                MusicBrowserView(model: model)
            } else if model.musicQueueOpen {
                MusicQueueView(model: model)
            } else {
                page.overlay(alignment: .topTrailing) {
                    HStack(spacing: 6) {
                        if hasQueue { queue }
                        browse
                    }
                }
            }
        }
        .foregroundStyle(.white)
    }

    /// Cider and the Music app expose their queue; Spotify's is not open to other apps.
    private var hasQueue: Bool {
        [CiderPlayback.bundleID, MusicSource.appleMusic.bundleID].contains(
            model.nowPlaying?.bundleID)
    }

    private var browse: some View {
        pill("magnifyingglass", help: "Search and pick music", action: model.openMusicBrowser)
    }

    private var queue: some View {
        pill("list.bullet", help: "Up next") {
            model.musicQueueOpen = true
            model.onQueueRefresh()
        }
    }

    private func pill(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 28, height: 28)
                .glassSurface(Circle(), fallback: 0.1)
                .contentShape(Circle())
        }
        .buttonStyle(.notch)
        .help(help)
    }

    @ViewBuilder private var page: some View {
        if let track = model.nowPlaying, model.settings.showMusic {
            HStack(spacing: 24) {
                VStack(spacing: 10) {
                    ArtworkView(
                        image: model.artwork, size: 104, radius: 16, motion: model.motionCover,
                        playing: track.isPlaying
                    )
                    .shadow(color: model.accent.opacity(0.4), radius: 14)
                    VStack(spacing: 2) {
                        Text(track.title).font(.system(size: 14, weight: .semibold))
                        Text(track.artist).font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    .lineLimit(1)
                    ProgressRow(
                        track: track, accent: model.accent,
                        seek: track.canSkipTracks ? { model.perform(.seek($0)) } : nil)
                    Controls(
                        isPlaying: track.isPlaying, canSkipTracks: track.canSkipTracks,
                        send: model.perform)
                }
                .frame(width: 240)
                lyrics(for: track)
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "music.note").font(.system(size: 22))
                Text("Nothing is playing").font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(.white.opacity(0.5))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder private func lyrics(for track: NowPlaying) -> some View {
        if let lyrics = model.lyrics, model.settings.showLyrics {
            // Driven by the display's refresh rate, so words and line changes move at 120 Hz.
            TimelineView(.animation) { timeline in
                let position = clock.position(
                    track.position(at: timeline.date), at: timeline.date,
                    playing: track.isPlaying && !model.renderingStill)
                let current = lyrics.index(at: position) ?? -1
                // A line grows and the one before it shrinks over the first 0.4 s of the new
                // line: the song's clock drives the change, so it needs no animation of its own.
                let ramp =
                    current >= 0
                    ? Self.smooth((position - lyrics.lines[current].time) / 0.4) : 0
                // The point the dimming is measured from; it glides from line to line.
                let focus = Double(current - 1) + ramp
                // A few lines either side of the one being sung; the column scrolls through
                // them continuously and stops at either end of the song.
                let lo = max(current - 3, 0)
                let window = lo..<min(lo + 14, lyrics.lines.count)
                LyricsColumn(focus: focus - Double(lo), spacing: 10) {
                    ForEach(Array(window), id: \.self) { index in
                        let weight =
                            index == current ? ramp : index == current - 1 ? 1 - ramp : 0
                        let dim = max(0.5 - 0.12 * abs(Double(index) - focus), 0.14)
                        // Laid out once at the large size and scaled on the GPU, so a line
                        // grows smoothly and never re-wraps on the way.
                        let scale = (15 + 12 * weight) / Self.lyricSize
                        ScaledLine(scale: scale) {
                            Group {
                                if lyrics.lines[index].text.isEmpty {
                                    InterludeDots(
                                        progress: index == current
                                            ? lyrics.interludeProgress(index, at: position) : 0,
                                        elapsed: position - lyrics.lines[index].time,
                                        state: index == current
                                            ? .active : index > current ? .upcoming : .past,
                                        size: Self.lyricSize)
                                } else {
                                    text(lyrics.lines[index], at: position, active: weight > 0.01)
                                }
                            }
                            .font(.system(size: Self.lyricSize, weight: .bold))
                            .foregroundStyle(.white.opacity(dim + (1 - dim) * weight))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .scaleEffect(scale, anchor: .topLeading)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // Lines fade in and out at the edges instead of being cut.
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: 0.025),
                            .init(color: .black, location: 0.92), .init(color: .clear, location: 1),
                        ], startPoint: .top, endPoint: .bottom))
            }
        } else {
            Text(model.settings.showLyrics ? "No synced lyrics for this track" : "Lyrics are off")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.4))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The size the line being sung is drawn at; the others are the same text scaled down.
    private static let lyricSize: CGFloat = 27

    /// The line's text; a line being sung (or just sung) shows its words lit letter by letter
    /// when the source times words.
    @ViewBuilder private func text(_ line: Lyrics.Line, at position: TimeInterval, active: Bool)
        -> some View
    {
        if active, !line.words.isEmpty {
            KaraokeLineView(line: line, position: position, size: Self.lyricSize)
        } else {
            Text(line.text)
        }
    }

    private static func smooth(_ value: Double) -> Double {
        let k = min(max(value, 0), 1)
        return k * k * (3 - 2 * k)
    }

}

/// Apple Music's three dots for a stretch with no singing: they light one by one as the break
/// goes on, breathe while it lasts and shrink away just before the next line.
struct InterludeDots: View {
    /// 0...1 through the break.
    let progress: Double
    /// Seconds into the break, so the breathing starts from rest instead of mid-swing.
    let elapsed: TimeInterval

    enum State { case active, upcoming, past }
    let state: State
    let size: CGFloat

    var body: some View {
        let dot = size * 0.42
        // The dots fill over the first 85 %, then the group shrinks out.
        let fill = min(progress / 0.85, 1)
        let active = state == .active
        let exit = active ? 1 - Self.smooth((progress - 0.85) / 0.15) : state == .past ? 0 : 1
        let breathe = active ? 1 + 0.07 * sin(max(elapsed, 0) * .pi * 2 / 2.4) : 1
        HStack(spacing: dot * 0.55) {
            ForEach(0..<3, id: \.self) { index in
                // Each dot fills in turn, eased; the ones still to come wait dim.
                let lit = active ? Self.smooth(fill * 3 - Double(index)) : 0
                Circle()
                    .frame(width: dot, height: dot)
                    .opacity(0.3 + 0.7 * lit)
            }
        }
        .scaleEffect(breathe * exit, anchor: .leading)
        .opacity(exit)
        .frame(height: size * 1.2, alignment: .leading)
    }

    private static func smooth(_ value: Double) -> Double {
        let k = min(max(value, 0), 1)
        return k * k * (3 - 2 * k)
    }
}

/// Lines top to bottom, scrolled so the fractional line `focus` is in the middle, but never
/// further than the last line's bottom: it glides as `focus` moves, at any line heights.
struct LyricsColumn: Layout {
    var focus: Double
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        guard !subviews.isEmpty else { return }
        let heights = subviews.map {
            $0.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
        }
        var tops: [CGFloat] = []
        var y: CGFloat = 0
        for height in heights {
            tops.append(y)
            y += height + spacing
        }
        let clamped = min(max(focus, 0), Double(subviews.count - 1))
        let index = Int(clamped)
        // The line being sung sits in the middle of the column: the centre of `focus` is scrolled
        // to the middle, except at either end of the song where the column stops.
        func centre(_ i: Int) -> CGFloat { tops[i] + heights[i] / 2 }
        let nextCentre = index + 1 < tops.count ? centre(index + 1) : centre(index)
        let mid = centre(index) + CGFloat(clamped - Double(index)) * (nextCentre - centre(index))
        let scroll = max(min(mid - bounds.height / 2, y - spacing - bounds.height), 0)
        for (subview, (top, height)) in zip(subviews, zip(tops, heights)) {
            subview.place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + top - scroll),
                proposal: ProposedViewSize(width: bounds.width, height: height))
        }
    }
}

/// Draws its content laid out `1 / scale` times wider and scaled down by `scale`: a line keeps
/// its wrapping while it grows or shrinks, and the scaling happens on the GPU.
struct ScaledLine: Layout {
    var scale: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 400
        let inner =
            subviews.first?.sizeThatFits(
                ProposedViewSize(width: width / scale, height: nil)) ?? .zero
        return CGSize(width: width, height: inner.height * scale)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        subviews.first?.place(
            at: bounds.origin, anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width / scale, height: nil))
    }
}
