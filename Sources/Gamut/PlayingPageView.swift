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
                        if model.nowPlaying?.bundleID == CiderPlayback.bundleID { queue }
                        browse
                    }
                }
            }
        }
        .foregroundStyle(.white)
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
                .background(Circle().fill(.white.opacity(0.1)))
                .contentShape(Circle())
        }
        .buttonStyle(.notch)
        .help(help)
    }

    @ViewBuilder private var page: some View {
        if let track = model.nowPlaying, model.settings.showMusic {
            HStack(spacing: 24) {
                VStack(spacing: 10) {
                    ArtworkView(image: model.artwork, size: 104, radius: 16)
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
            TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
                let current = lyrics.index(at: track.position(at: timeline.date)) ?? -1
                let window = (current - 3)...(current + 3)
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(window), id: \.self) { index in
                        let isCurrent = index == current
                        Text(lyrics.lines.indices.contains(index) ? line(lyrics, index) : " ")
                            .font(.system(size: isCurrent ? 21 : 15, weight: .bold))
                            .foregroundStyle(
                                .white.opacity(
                                    isCurrent ? 1 : 0.5 - 0.12 * Double(abs(index - current)))
                            )
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .animation(.easeInOut(duration: 0.3), value: current)
            }
        } else {
            Text(model.settings.showLyrics ? "No synced lyrics for this track" : "Lyrics are off")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.4))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func line(_ lyrics: Lyrics, _ index: Int) -> String {
        let text = lyrics.lines[index].text
        return text.isEmpty ? "♪" : text
    }
}
