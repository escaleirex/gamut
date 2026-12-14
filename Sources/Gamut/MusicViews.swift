import AppKit
import GamutCore
import SwiftUI

struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    let radius: CGFloat
    /// Apple's motion artwork; the still cover shows until its first frame.
    var motion: URL?
    var playing = true

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    LinearGradient(
                        colors: [Color(white: 0.25), Color(white: 0.12)], startPoint: .top,
                        endPoint: .bottom)
                    Image(systemName: "music.note")
                        .font(.system(size: size * 0.45, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
        }
        .overlay {
            if let motion { MotionCover(url: motion, playing: playing, pixels: size * 2) }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Bars that bounce while music plays, tinted with the artwork's color.
struct WaveformView: View {
    let isPlaying: Bool
    let color: Color
    var barCount = 4
    var height: CGFloat = 14
    var levels: [Double]?
    var still = false

    var body: some View {
        // 20 fps reads as smooth for bouncing bars at a fraction of the cost of 60.
        TimelineView(
            .animation(minimumInterval: 1.0 / 20, paused: !isPlaying || levels != nil || still)
        ) {
            timeline in
            let time = still ? 0 : timeline.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<barCount, id: \.self) { index in
                    Capsule()
                        .fill(color)
                        .frame(width: 3, height: height * level(index, time))
                }
            }
            .frame(height: height)
        }
    }

    private func level(_ index: Int, _ time: TimeInterval) -> CGFloat {
        guard isPlaying else { return 0.25 }
        if let levels, levels.indices.contains(index) { return CGFloat(levels[index]) }
        let speeds = [5.3, 7.1, 6.2, 8.4, 5.9]
        let phase = Double(index) * 1.7
        let wave = abs(sin(time * speeds[index % speeds.count] + phase))
        let wobble = abs(sin(time * 2.3 + phase * 0.5))
        return 0.3 + 0.7 * CGFloat(wave * 0.7 + wobble * 0.3)
    }
}

/// Live activity on the notch ears: artwork left, waveform right.
struct CompactMusicView: View {
    let model: NotchModel
    @Environment(\.notchGeometry) private var geometry

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !needsYou)) { timeline in
            let blink = model.renderingStill ? 0.75 : SignalView.blink(at: timeline.date)
            HStack(spacing: 0) {
                ArtworkView(
                    image: model.artwork, size: 22, radius: 6, motion: model.motionCover,
                    playing: model.nowPlaying?.isPlaying ?? false
                )
                .overlay(alignment: .bottomTrailing) {
                    // With agents on the right ear the signal joins them there instead.
                    if let signal = model.signal, !model.showCompactAgents {
                        SignalView.Icon(signal: signal, blink: blink, size: 9)
                            .padding(2)
                            .background(Circle().fill(.black))
                            .offset(x: 6, y: 6)
                    }
                }
                if model.showCompactAgents {
                    // Agents joined: the music stays on the left, the agents take the right.
                    WaveformView(
                        isPlaying: model.nowPlaying?.isPlaying ?? false, color: model.accent,
                        levels: model.waveformLevels, still: model.renderingStill
                    )
                    .padding(.leading, 8)
                    Spacer(minLength: geometry.hasHardwareNotch ? 0 : 12)
                    if let signal = model.signal {
                        SignalView.Icon(signal: signal, blink: blink, size: 10)
                            .padding(.trailing, 8)
                    }
                    AgentCounts(model: model)
                    if model.statusRing != nil { LimitGauge(model: model).padding(.leading, 8) }
                } else {
                    Spacer(minLength: 0)
                    WaveformView(
                        isPlaying: model.nowPlaying?.isPlaying ?? false, color: model.accent,
                        levels: model.waveformLevels, still: model.renderingStill)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: geometry.notch.height)
            .overlay {
                if needsYou {
                    SignalView.outline(blink: blink, roundedTop: !geometry.hasHardwareNotch)
                }
            }
        }
    }

    private var needsYou: Bool { model.signal?.isNeedsYou ?? false }
}

struct ExpandedMusicView: View {
    let model: NotchModel
    @Environment(\.notchGeometry) private var geometry

    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: geometry.notch.height)
                .overlay(alignment: .trailing) {
                    let waiting = model.waitingCount
                    if waiting > 0 {
                        let earWidth =
                            (NotchLayout.expandedSize.width - geometry.notch.width) / 2
                        Label("\(waiting) waiting", systemImage: "bell.badge")
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .foregroundStyle(Color(hex: 0xF59E0B))
                            .frame(width: max(0, earWidth - 20), alignment: .trailing)
                            .padding(.trailing, 20)
                    }
                }
            if let track = model.nowPlaying {
                HStack(alignment: .center, spacing: 14) {
                    ArtworkView(
                        image: model.artwork, size: 84, radius: 14, motion: model.motionCover,
                        playing: track.isPlaying
                    )
                    .shadow(color: model.accent.opacity(0.35), radius: 12)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(track.title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                Text(track.artist)
                                    .font(.system(size: 13))
                                    .foregroundStyle(.white.opacity(0.6))
                            }
                            .lineLimit(1)
                            Spacer(minLength: 8)
                            // ImageRenderer washes out the whole still when it draws an app icon.
                            if !model.renderingStill {
                                PlayerIcon(bundleID: track.bundleID)
                            }
                        }
                        ProgressRow(
                            track: track, accent: model.accent,
                            seek: track.canSkipTracks ? { model.perform(.seek($0)) } : nil)
                        Controls(
                            isPlaying: track.isPlaying, canSkipTracks: track.canSkipTracks,
                            send: model.perform)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                if let lyrics = model.lyrics {
                    LyricLine(lyrics: lyrics, track: track, accent: model.accent)
                }
            }
        }
    }
}

private struct PlayerIcon: View {
    let bundleID: String

    var body: some View {
        if let icon {
            Image(decorative: icon, scale: 2)
                .resizable()
                .frame(width: 18, height: 18)
                .opacity(0.9)
        }
    }

    /// App icons hold many representations; one small bitmap is all this needs.
    private var icon: CGImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        else { return nil }
        var rect = CGRect(x: 0, y: 0, width: 36, height: 36)
        return NSWorkspace.shared.icon(forFile: url.path)
            .cgImage(forProposedRect: &rect, context: nil, hints: nil)
    }
}

/// The line being sung, under the player.
private struct LyricLine: View {
    let lyrics: Lyrics
    let track: NowPlaying
    let accent: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { timeline in
            let line = lyrics.line(at: track.position(at: timeline.date)) ?? "♪"
            Text(line)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(accent)
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, alignment: .center)
                .id(line)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.25), value: line)
        }
        .frame(height: NotchLayout.lyricsHeight, alignment: .top)
    }
}

struct ProgressRow: View {
    let track: NowPlaying
    let accent: Color
    /// Drag or click the bar to jump; nil when the player can't seek.
    var seek: ((TimeInterval) -> Void)?
    @State private var dragging: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
            let live = track.position(at: timeline.date)
            let position = dragging.map { $0 * track.duration } ?? live
            let fraction = track.duration > 0 ? position / track.duration : 0
            HStack(spacing: 8) {
                Text(format(position))
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.18))
                        Capsule().fill(accent).frame(width: proxy.size.width * fraction)
                    }
                    .frame(height: dragging == nil ? 4 : 6)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(scrub(width: proxy.size.width))
                    .animation(.easeOut(duration: 0.12), value: dragging == nil)
                }
                .frame(height: 16)
                Text("-" + format(max(track.duration - position, 0)))
            }
            .font(.system(size: 10, weight: .medium).monospacedDigit())
            .foregroundStyle(.white.opacity(0.55))
        }
    }

    private func scrub(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard seek != nil, track.duration > 0, width > 0 else { return }
                dragging = min(max(value.location.x / width, 0), 1)
            }
            .onEnded { value in
                defer { dragging = nil }
                guard let seek, track.duration > 0, width > 0 else { return }
                seek(min(max(value.location.x / width, 0), 1) * track.duration)
            }
    }

    private func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct Controls: View {
    let isPlaying: Bool
    let canSkipTracks: Bool
    let send: (MediaCommand) -> Void

    var body: some View {
        HStack(spacing: 28) {
            button("backward.fill", size: 16) { send(.previousTrack) }
                .disabled(!canSkipTracks)
                .opacity(canSkipTracks ? 1 : 0.3)
            button(isPlaying ? "pause.fill" : "play.fill", size: 22) { send(.togglePlayPause) }
            button("forward.fill", size: 16) { send(.nextTrack) }
                .disabled(!canSkipTracks)
                .opacity(canSkipTracks ? 1 : 0.3)
        }
        .frame(maxWidth: .infinity)
    }

    private func button(_ symbol: String, size: CGFloat, action: @escaping () -> Void)
        -> some View
    {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.notch)
    }
}
