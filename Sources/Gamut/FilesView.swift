import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// A shelf: drop files here to carry them between apps, drag them out again or AirDrop them.
struct FilesView: View {
    let model: NotchModel

    private var layout: some View {
        HStack(spacing: 12) {
            shelf
            airDrop
        }
        .foregroundStyle(.white)
    }

    /// `ImageRenderer` can't draw a drop target, so previews get the bare layout.
    @ViewBuilder var body: some View {
        if model.renderingStill {
            layout
        } else {
            layout.dropDestination(for: URL.self) { urls, _ in
                model.stage(urls)
                return !urls.isEmpty
            }
        }
    }

    private var shelf: some View {
        Group {
            if model.staged.isEmpty {
                Button(action: model.onChooseFiles) {
                    VStack(spacing: 6) {
                        Image(systemName: "tray.and.arrow.down").font(.system(size: 22))
                        Text("Drop files here to stage them")
                            .font(.system(size: 13, weight: .semibold))
                        Text("or click to browse").font(.system(size: 11))
                    }
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.notch)
            } else {
                PageScroll(still: model.renderingStill) {
                    // Rows of five: `ImageRenderer` can't draw a lazy grid.
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(stride(from: 0, to: model.staged.count, by: 5)), id: \.self) {
                            start in
                            HStack(spacing: 8) {
                                ForEach(
                                    model.staged[start..<min(start + 5, model.staged.count)],
                                    id: \.self
                                ) {
                                    StagedTile(model: model, url: $0)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(.white.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        )
    }

    private var airDrop: some View {
        Button {
            let service = NSSharingService(named: .sendViaAirDrop)
            if !model.staged.isEmpty, service?.canPerform(withItems: model.staged) == true {
                service?.perform(withItems: model.staged)
            } else {
                NSWorkspace.shared.open(
                    URL(
                        fileURLWithPath:
                            "/System/Library/CoreServices/Finder.app/Contents/Applications/AirDrop.app"
                    ))
            }
        } label: {
            VStack(spacing: 8) {
                Image(systemName: "dot.radiowaves.up.forward")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x0A84FF))
                    .frame(width: 66, height: 66)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(hex: 0x0A84FF, opacity: 0.14)))
                Text("AirDrop").font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .padding(.horizontal, 8)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.notch)
        .help(model.staged.isEmpty ? "Open AirDrop" : "AirDrop the staged files")
    }
}

private struct StagedTile: View {
    let model: NotchModel
    let url: URL

    var body: some View {
        VStack(spacing: 4) {
            Group {
                // ImageRenderer washes out the whole still when it draws an app icon.
                if model.renderingStill {
                    Image(systemName: "doc.fill").resizable().scaledToFit().padding(6)
                        .foregroundStyle(.white.opacity(0.6))
                } else {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
                }
            }
            .frame(width: 44, height: 44)
            Text(url.lastPathComponent)
                .font(.system(size: 10)).lineLimit(2).multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.8))
        }
        .frame(width: 84, height: 78)
        .contentShape(Rectangle())
        .onTapGesture { NSWorkspace.shared.open(url) }
        .onDrag { NSItemProvider(object: url as NSURL) }
        .overlay(alignment: .topTrailing) {
            Button {
                model.unstage(url)
            } label: {
                Image(systemName: "xmark.circle.fill").font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .buttonStyle(.notch)
            .help("Remove from the shelf")
        }
    }
}
