import GamutCore
import SwiftUI

/// Cider's play queue: what is playing, then what comes next; click a track to jump to it.
struct MusicQueueView: View {
    let model: NotchModel

    private var current: Int? {
        guard let id = model.nowPlaying?.trackURI else { return nil }
        return model.musicQueue.firstIndex { $0.id == id }
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            content
        }
        .foregroundStyle(.white)
        // The queue moves on by itself when a track ends.
        .task(id: model.nowPlaying?.trackURI) { model.onQueueRefresh() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                model.musicQueueOpen = false
            } label: {
                Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(.white.opacity(0.12)))
                    .contentShape(Circle())
            }
            .buttonStyle(.notch)
            Text("Up next").font(.system(size: 13, weight: .semibold))
            Spacer()
            if let current {
                Text("\(model.musicQueue.count - current - 1) to go")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            }
        }
    }

    @ViewBuilder private var content: some View {
        if let current {
            PageScroll(still: model.renderingStill) {
                VStack(spacing: 4) {
                    ForEach(Array(model.musicQueue.enumerated()), id: \.offset) { index, item in
                        if index >= current { row(item, index: index, isCurrent: index == current) }
                    }
                }
            }
        } else {
            Text(model.musicQueue.isEmpty ? "The queue is empty." : "Nothing queued after this.")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func row(_ item: MusicItem, index: Int, isCurrent: Bool) -> some View {
        Button {
            if !isCurrent { model.onQueueJump(index) }
        } label: {
            HStack(spacing: 10) {
                cover(item)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    Text(item.subtitle).font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: isCurrent ? "waveform" : "play.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(isCurrent ? model.accent : .white.opacity(0.3))
            }
            .padding(5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.white.opacity(isCurrent ? 0.12 : 0.06))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.notch)
    }

    @ViewBuilder private func cover(_ item: MusicItem) -> some View {
        let fallback = ZStack {
            Color(white: 0.2)
            Image(systemName: "music.note").font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.5))
        }
        Group {
            if let url = item.artworkURL, !model.renderingStill {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().aspectRatio(contentMode: .fill)
                    } else {
                        fallback
                    }
                }
            } else {
                fallback
            }
        }
        .frame(width: 36, height: 36)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}
