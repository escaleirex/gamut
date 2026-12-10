import GamutCore
import SwiftUI

/// Search, and what you played lately, in whichever player you pick; opened from the Playing page.
struct MusicBrowserView: View {
    let model: NotchModel

    private var shown: [MusicItem] {
        model.musicQuery.isEmpty ? model.musicRecents : model.musicResults
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            content
        }
        .foregroundStyle(.white)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button {
                model.musicBrowserOpen = false
            } label: {
                Image(systemName: "chevron.left").font(.system(size: 12, weight: .bold))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(.white.opacity(0.12)))
                    .contentShape(Circle())
            }
            .buttonStyle(.notch)
            HStack(spacing: 2) {
                ForEach(MusicSource.allCases) { source in sourceChip(source) }
            }
            .padding(3)
            .background(Capsule().fill(.white.opacity(0.08)))
            search
        }
    }

    private func sourceChip(_ source: MusicSource) -> some View {
        let selected = model.musicSource == source
        return Button {
            model.musicSource = source
            model.onMusicQuery()
        } label: {
            Text(source.name).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(selected ? .black : .white.opacity(0.7))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(selected ? Brand.lavender : .clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.notch)
    }

    private var placeholder: String {
        model.musicSource == .spotify ? "Paste a Spotify link" : "Search \(model.musicSource.name)"
    }

    private var search: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.4))
            if model.renderingStill {
                Text(placeholder).foregroundStyle(.white.opacity(0.4))
                Spacer()
            } else {
                TextField(
                    placeholder,
                    text: Binding(
                        get: { model.musicQuery },
                        set: {
                            model.musicQuery = $0
                            model.onMusicQuery()
                        })
                )
                .textFieldStyle(.plain)
            }
            if model.musicBusy { ProgressView().controlSize(.small).scaleEffect(0.7) }
        }
        .font(.system(size: 12))
        .padding(.horizontal, 10).frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white.opacity(0.08)))
    }

    @ViewBuilder private var content: some View {
        if shown.isEmpty {
            Text(
                model.musicNote
                    ?? (model.musicBusy
                        ? "Looking…"
                        : model.musicQuery.isEmpty
                            ? "Nothing played lately." : "Nothing found.")
            )
            .font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            PageScroll(still: model.renderingStill) {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(sections, id: \.title) { section in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(section.title).font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.5))
                            ForEach(
                                Array(stride(from: 0, to: section.items.count, by: 2)), id: \.self
                            ) { start in
                                HStack(spacing: 8) {
                                    row(section.items[start])
                                    if start + 1 < section.items.count {
                                        row(section.items[start + 1])
                                    } else {
                                        Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// Items grouped by what they are, in the order people look for them.
    private var sections: [(title: String, items: [MusicItem])] {
        let order: [(MusicItem.Kind, String)] = [
            (.playlist, "Playlists"), (.album, "Albums"), (.single, "Singles"),
            (.song, "Songs"), (.station, "Stations"),
        ]
        return order.compactMap { kind, title in
            let items = shown.filter { $0.kind == kind }
            return items.isEmpty ? nil : (title, items)
        }
    }

    private func row(_ item: MusicItem) -> some View {
        Button {
            model.onMusicPlay(item)
        } label: {
            HStack(spacing: 10) {
                cover(item)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle).font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "play.fill").font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.3))
            }
            .padding(5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white.opacity(0.06))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.notch)
    }

    @ViewBuilder private func cover(_ item: MusicItem) -> some View {
        let size: CGFloat = 36
        let fallback = ZStack {
            Color(white: 0.2)
            Image(systemName: symbol(item.kind)).font(.system(size: 14))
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
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private func symbol(_ kind: MusicItem.Kind) -> String {
        switch kind {
        case .song, .single: "music.note"
        case .album: "square.stack.fill"
        case .playlist: "music.note.list"
        case .station: "dot.radiowaves.left.and.right"
        }
    }
}
