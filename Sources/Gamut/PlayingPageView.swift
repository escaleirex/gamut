import GamutCore
import SwiftUI

/// The player with the lyrics beside it: the line being sung is large, its neighbours fade.
struct PlayingPageView: View {
    let model: NotchModel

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
                let position = track.position(at: timeline.date)
                let current = lyrics.index(at: position) ?? -1
                // A line grows and the one before it shrinks over the first 0.4 s of the new
                // line: the song's clock drives the change, so it needs no animation of its own.
                let ramp =
                    current >= 0
                    ? Self.smooth((position - lyrics.lines[current].time) / 0.4) : 0
                // The point the rows are measured from; it glides from line to line.
                let focus = Double(current - 1) + ramp
                // The window follows the line being sung, but stops at either end of the song:
                // the first lines sit at the top at first, the last ones at the bottom.
                let rows = 6
                let first = min(max(current - 2, 0), max(lyrics.lines.count - rows, 0))
                let window = first..<min(first + rows, lyrics.lines.count)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(window), id: \.self) { index in
                        let weight =
                            index == current ? ramp : index == current - 1 ? 1 - ramp : 0
                        let size = 15 + 12 * weight
                        let dim = max(0.5 - 0.12 * abs(Double(index) - focus), 0.14)
                        Group {
                            if lyrics.lines[index].text.isEmpty {
                                InterludeDots(
                                    progress: index == current
                                        ? lyrics.interludeProgress(index, at: position) : 0,
                                    position: position, active: index == current, size: size)
                            } else {
                                text(
                                    lyrics.lines[index], at: position, size: size,
                                    active: weight > 0.01)
                            }
                        }
                        .font(.system(size: size, weight: .bold))
                        .foregroundStyle(.white.opacity(dim + (1 - dim) * weight))
                        .lineLimit(weight > 0.5 ? 2 : 1)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                // When the window moves a row, the rows slide instead of jumping.
                .animation(.smooth(duration: 0.4), value: first)
            }
        } else {
            Text(model.settings.showLyrics ? "No synced lyrics for this track" : "Lyrics are off")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.4))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The line's text; a line being sung (or just sung) shows its words lit letter by letter
    /// when the source times words.
    @ViewBuilder private func text(
        _ line: Lyrics.Line, at position: TimeInterval, size: CGFloat, active: Bool
    ) -> some View {
        if active, !line.words.isEmpty {
            KaraokeLineView(line: line, position: position, size: size)
        } else {
            Text(display(line))
        }
    }

    private static func smooth(_ value: Double) -> Double {
        let k = min(max(value, 0), 1)
        return k * k * (3 - 2 * k)
    }

    private func display(_ line: Lyrics.Line) -> String {
        line.text.isEmpty ? "♪" : line.text
    }
}

/// Apple Music's three dots for a stretch with no singing: they light one by one as the break
/// goes on, breathe while it lasts and shrink away just before the next line.
struct InterludeDots: View {
    /// 0...1 through the break.
    let progress: Double
    /// The song's clock, for the breathing.
    let position: TimeInterval
    let active: Bool
    let size: CGFloat

    var body: some View {
        let dot = size * 0.42
        // The dots fill over the first 85 %, then the group shrinks out.
        let fill = min(progress / 0.85, 1)
        let exit = active ? 1 - Self.smooth((progress - 0.85) / 0.15) : 1
        let breathe = active ? 1 + 0.07 * sin(position * .pi * 2 / 2.4) : 1
        HStack(spacing: dot * 0.55) {
            ForEach(0..<3, id: \.self) { index in
                let lit = active ? min(max(fill * 3 - Double(index), 0), 1) : 1
                Circle()
                    .frame(width: dot, height: dot)
                    .opacity(active ? 0.3 + 0.7 * lit : 1)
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
