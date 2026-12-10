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
                .fill(.white.opacity(model.staged.isEmpty ? 0 : 0.04))
                .strokeBorder(
                    .white.opacity(model.staged.isEmpty ? 0.2 : 0.06),
                    style: StrokeStyle(lineWidth: 1, dash: model.staged.isEmpty ? [5, 4] : []))
        )
    }

    private var airDrop: some View {
        AirDropCard(model: model)
    }
}

/// Sends files with AirDrop: click to send the shelf, or drop files straight onto it.
private struct AirDropCard: View {
    let model: NotchModel
    @State private var targeted = false

    private static let blue = Color(hex: 0x0A84FF)

    /// Shows the AirDrop sheet for `urls`, or opens the AirDrop window when there is nothing to send.
    private func send(_ urls: [URL]) -> Bool {
        let service = NSSharingService(named: .sendViaAirDrop)
        guard !urls.isEmpty, let service, service.canPerform(withItems: urls) else {
            NSWorkspace.shared.open(
                URL(
                    fileURLWithPath:
                        "/System/Library/CoreServices/Finder.app/Contents/Applications/AirDrop.app")
            )
            return false
        }
        service.perform(withItems: urls)
        return true
    }

    private var subtitle: String {
        switch model.staged.count {
        case 0: "Drop files to send"
        case 1: "Send 1 item"
        case let n: "Send \(n) items"
        }
    }

    private var card: some View {
        Button {
            _ = send(model.staged)
        } label: {
            VStack(spacing: 12) {
                AirDropGlyph().fill(Self.blue).frame(width: 46, height: 46)
                VStack(spacing: 3) {
                    Text("AirDrop").font(.system(size: 13, weight: .semibold))
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                }
            }
            .frame(width: 136)
            .frame(maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Self.blue.opacity(targeted ? 0.24 : 0.1))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Self.blue.opacity(targeted ? 0.7 : 0.18), lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.notch)
        .animation(.easeOut(duration: 0.15), value: targeted)
        .help(model.staged.isEmpty ? "Open AirDrop" : "AirDrop the staged files")
    }

    @ViewBuilder var body: some View {
        if model.renderingStill {
            card
        } else {
            card.dropDestination(for: URL.self) { urls, _ in
                send(urls)
            } isTargeted: {
                targeted = $0
            }
        }
    }
}

/// The AirDrop mark: a dot inside three rings open at the bottom, drawn so it tints and renders in stills.
struct AirDropGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let line = radius * 0.1
        var rings = Path()
        for scale in [0.36, 0.64, 0.92] {
            let r = radius * scale - line / 2
            // Open 76° at the bottom (90° points down in view coordinates).
            let start = Angle.degrees(128).radians
            rings.move(to: CGPoint(x: center.x + r * cos(start), y: center.y + r * sin(start)))
            rings.addArc(
                center: center, radius: r, startAngle: .degrees(128), endAngle: .degrees(52),
                clockwise: false)
        }
        var glyph = rings.strokedPath(StrokeStyle(lineWidth: line, lineCap: .round))
        let dot = radius * 0.15
        glyph.addEllipse(
            in: CGRect(x: center.x - dot, y: center.y - dot, width: dot * 2, height: dot * 2))
        return glyph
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
