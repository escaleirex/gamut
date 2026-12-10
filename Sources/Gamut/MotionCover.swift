import AVFoundation
import AppKit
import SwiftUI

/// A muted, looping HLS video, asked for no more pixels than the cover shows.
struct MotionCover: NSViewRepresentable {
    let url: URL
    let playing: Bool
    let pixels: CGFloat

    func makeNSView(context: Context) -> MotionCoverView {
        MotionCoverView(url: url, pixels: pixels)
    }

    func updateNSView(_ view: MotionCoverView, context: Context) {
        view.setPlaying(playing)
    }

    static func dismantleNSView(_ view: MotionCoverView, coordinator: ()) {
        view.stop()
    }
}

final class MotionCoverView: NSView {
    private let player = AVQueuePlayer()
    private var looper: AVPlayerLooper?

    init(url: URL, pixels: CGFloat) {
        super.init(frame: .zero)
        let item = AVPlayerItem(url: url)
        item.preferredMaximumResolution = CGSize(width: pixels, height: pixels)
        player.isMuted = true
        looper = AVPlayerLooper(player: player, templateItem: item)
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspectFill
        self.layer = layer
        wantsLayer = true
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    func setPlaying(_ playing: Bool) {
        if playing { player.play() } else { player.pause() }
    }

    func stop() {
        player.pause()
        looper?.disableLooping()
        player.removeAllItems()
    }
}
