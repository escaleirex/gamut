import AppKit
import GamutCore
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// `Gamut preview-gifs <dir>`: the README's animations, drawn from the app's own views with
/// demo data on a plain background, so no real session, window or wallpaper ends up in them.
extension PreviewRenderer {
    private struct Step {
        let scene: Scene
        let seconds: Double
        /// A moving step is drawn 30 times a second, `tweak` getting how far through it we are
        /// (0...1); a still one is a single frame held for `seconds`.
        var moving = false
        /// Fades in from the previous step instead of cutting to it.
        var fade = false
        var tweak: (NotchModel, Double) -> Void = { _, _ in }
    }

    private static let fps = 30.0
    private static let fadeFrames = 8

    private static let gifGeometry = NotchGeometry(
        screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        topLeftArea: CGRect(x: 0, y: 950, width: 663, height: 32),
        topRightArea: CGRect(x: 849, y: 950, width: 663, height: 32))

    private static func page(_ tab: AgentsTab, music: Bool = false) -> Scene {
        Scene(
            name: "", tab: tab, sessions: t3Sessions, music: music, agentsOpen: true, pages: true)
    }

    static func renderGIFs(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let samples = PreviewRenderer.loadSamples
        let home = Step(scene: page(.home), seconds: 3, moving: true) { model, p in
            let shown = min(samples.count, 10 + Int(p * Double(samples.count - 10)))
            model.countdown.start(1500, now: Date().addingTimeInterval(-p * 25))
            for (cpu, gpu) in samples.prefix(shown) {
                model.cpuHistory.add(cpu)
                model.gpuHistory.add(gpu)
            }
            model.cpuLoad = samples[shown - 1].0
            model.gpuLoad = samples[shown - 1].1
        }
        let playing = Step(scene: page(.playing, music: true), seconds: 5, moving: true, fade: true)
        { model, p in
            model.nowPlaying?.elapsed = 42 + 40 * p
            model.nowPlaying?.sampledAt = Date()
        }
        let activities: [AgentActivity] = [.waitingForUser, .usingTool("Bash"), .thinking]
        let sessions = activities.enumerated().map { index, activity in
            Step(scene: page(.sessions), seconds: 0.9, fade: index == 0) { model, _ in
                model.codeSessions = model.codeSessions.map {
                    var session = $0
                    if session.id == "t3:d" { session.activity = activity }
                    return session
                }
            }
        }
        let files = (0...3).map { shelf in
            Step(scene: page(.files), seconds: shelf == 0 ? 1.0 : 0.7, fade: shelf == 0) {
                model, _ in
                model.staged = Array(model.staged.prefix(shelf))
            }
        }
        let clipboard = (1...4).map { shown in
            Step(scene: page(.clipboard), seconds: shown == 4 ? 1.4 : 0.7, fade: shown == 1) {
                model, _ in
                let items = model.clipboard.items.reversed().prefix(shown)
                model.clipboard = ClipboardHistory()
                for item in items { model.clipboard.add(item) }
            }
        }
        let tourSize = CGSize(width: 840, height: 470)
        try writeGIF(
            [home, playing] + sessions + files + clipboard, size: tourSize,
            to: directory.appending(path: "tour.gif"))
        // Stills for the README: each page as its last frame shows it.
        for (step, name) in [
            (home, "page-home"), (playing, "page-playing"), (sessions[0], "agents-sessions"),
            (files[3], "page-files"), (clipboard[3], "page-clipboard"),
        ] {
            try writePNG(
                image(step, size: tourSize), to: directory.appending(path: "\(name).png"))
        }
        let chat = Step(
            scene: Scene(
                name: "", sessions: t3Sessions, agentsOpen: true, t3Chat: true, live: true),
            seconds: 0)
        try writePNG(
            image(chat, size: CGSize(width: 840, height: 392)),
            to: directory.appending(path: "agents-conversation.png"))
        let usage = Step(
            scene: Scene(
                name: "", tab: .usage, sessions: t3Sessions, agentsOpen: true, usage: true),
            seconds: 0)
        try writePNG(
            image(usage, size: CGSize(width: 840, height: 470)),
            to: directory.appending(path: "agents-usage.png"))

        let browser = Step(
            scene: Scene(
                name: "", tab: .playing, sessions: t3Sessions, music: true, agentsOpen: true,
                pages: true, browser: true), seconds: 0)
        try writePNG(
            image(browser, size: CGSize(width: 840, height: 470)),
            to: directory.appending(path: "page-music-browser.png"))
        let queue = Step(
            scene: Scene(
                name: "", tab: .playing, sessions: t3Sessions, music: true, agentsOpen: true,
                pages: true, queue: true), seconds: 0)
        try writePNG(
            image(queue, size: CGSize(width: 840, height: 470)),
            to: directory.appending(path: "page-music-queue.png"))
        let notes = Step(scene: page(.notes), seconds: 0)
        try writePNG(
            image(notes, size: CGSize(width: 840, height: 470)),
            to: directory.appending(path: "page-notes.png"))

        let compact = Step(
            scene: Scene(name: "", music: true), seconds: 1.5, moving: true
        ) { model, p in
            model.nowPlaying?.elapsed = 60 + 2 * p
        }
        let expanded = Step(
            scene: Scene(name: "", music: true, hovering: true), seconds: 5, moving: true,
            fade: true
        ) { model, p in
            model.lyrics = Lyrics(lrc: sampleLyricsText)
            model.nowPlaying?.elapsed = 42 + 40 * p
            model.nowPlaying?.sampledAt = Date()
        }
        try writeGIF(
            [compact, expanded], size: CGSize(width: 544, height: 190),
            to: directory.appending(path: "music.gif"))

        // Dictation: the words show up as they are spoken, then the local model tidies them.
        let spoken =
            "so the thing i want to change is how the island opens when i hold the key and the words show up while i am still talking"
            .split(separator: " ")
        let talking = Step(
            scene: Scene(name: "", dictating: true), seconds: 4, moving: true
        ) { model, p in
            model.dictationText = spoken.prefix(Int(p * Double(spoken.count))).joined(
                separator: " ")
            model.dictationLevels = (0..<7).map { (bar: Int) -> Float in
                let phase: Double = p * 60 + Double(bar) * 1.3
                return Float(0.25 + 0.7 * abs(sin(phase)))
            }
        }
        let cleaning = Step(
            scene: Scene(
                name: "", dictating: true, dictationText: spoken.joined(separator: " "),
                dictationStatus: "Cleaning up…"), seconds: 1.0, fade: true)
        let typed = Step(
            scene: Scene(
                name: "", dictating: true,
                dictationText:
                    "So the thing I want to change is how the island opens when I hold the key, and the words show up while I am still talking."
            ), seconds: 2.2, fade: true)
        try writeGIF(
            [talking, cleaning, typed], size: CGSize(width: 584, height: 170),
            to: directory.appending(path: "dictation.gif"))

        let waiting = t3Thread(
            "d", "Draft the release notes", project: "Giz", .waitingForUser, minutesAgo: 1)
        let working = t3Thread(
            "a", "Fix the onboarding flow", project: "Hopper", .thinking, minutesAgo: 0)
        var finished = working
        finished.activity = .idle
        let signals: [Step] = [
            Step(scene: Scene(name: "", sessions: t3Sessions, quiet: true), seconds: 1.4),
            Step(scene: Scene(name: "", sessions: [waiting]), seconds: 1.2, fade: true),
            Step(
                scene: Scene(name: "", sessions: t3Sessions, music: true, quiet: true),
                seconds: 1.4, fade: true),
            Step(
                scene: Scene(name: "", sessions: [finished], before: [working]), seconds: 1.2,
                fade: true),
        ]
        try writeGIF(
            signals, size: CGSize(width: 544, height: 70),
            to: directory.appending(path: "signals.gif"))
    }

    private static func image(_ step: Step, size: CGSize, progress: Double = 1) throws -> CGImage {
        let scale: CGFloat = 1.5
        let model = makeModel(step.scene, geometry: gifGeometry)
        step.tweak(model, progress)
        let panel = NotchLayout.panelFrame(for: gifGeometry)
        let view = NotchRootView(model: model)
            .frame(width: panel.width, height: panel.height)
            .background(Color(hex: 0x23233A))
        let full: CGImage?
        if step.scene.live {
            // Text fields and selectable text are AppKit views, which only a window draws.
            let host = NSHostingView(rootView: view)
            host.frame = CGRect(origin: .zero, size: panel.size)
            let window = NSWindow(
                contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            host.layoutSubtreeIfNeeded()
            let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)
            if let rep { host.cacheDisplay(in: host.bounds, to: rep) }
            full = rep?.cgImage
        } else {
            let renderer = ImageRenderer(content: view)
            renderer.scale = scale
            full = renderer.cgImage
        }
        guard let full else { throw CocoaError(.fileWriteUnknown) }
        // A window draws at the screen's scale, `ImageRenderer` at the one asked for.
        let drawn = CGFloat(full.width) / panel.width
        let crop = CGRect(
            x: (panel.width - size.width) / 2 * drawn, y: 0, width: size.width * drawn,
            height: size.height * drawn)
        guard let image = full.cropping(to: crop) else { throw CocoaError(.fileWriteUnknown) }
        return image
    }

    private static func writePNG(_ image: CGImage, to url: URL) throws {
        guard
            let destination = CGImageDestinationCreateWithURL(
                url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        print(url.path)
    }

    /// `previous` and `next` blended; `amount` 0 is all `previous`, 1 all `next`.
    private static func blend(_ previous: CGImage, _ next: CGImage, amount: Double) -> CGImage? {
        guard
            let context = CGContext(
                data: nil, width: next.width, height: next.height, bitsPerComponent: 8,
                bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: next.width, height: next.height)
        context.draw(previous, in: bounds)
        context.setAlpha(amount)
        context.draw(next, in: bounds)
        return context.makeImage()
    }

    /// 30 frames a second as whole hundredths of a second: 3, 3, 4, 3, 3, 4…
    private static func hundredths(frame k: Int) -> Double {
        let first = (Double(k) * 100 / fps).rounded()
        let next = (Double(k + 1) * 100 / fps).rounded()
        return (next - first) / 100
    }

    private static func writeGIF(_ steps: [Step], size: CGSize, to url: URL) throws {
        var frames: [(image: CGImage, delay: Double)] = []
        for step in steps {
            let images: [CGImage]
            if step.moving {
                let count = Int(step.seconds * fps)
                images = try (0..<count).map {
                    try image(step, size: size, progress: Double($0) / Double(count - 1))
                }
            } else {
                images = [try image(step, size: size)]
            }
            if step.fade, let last = frames.last?.image {
                for k in 1...fadeFrames {
                    let t = Double(k) / Double(fadeFrames + 1)
                    guard let mixed = blend(last, images[0], amount: t * t * (3 - 2 * t)) else {
                        throw CocoaError(.fileWriteUnknown)
                    }
                    frames.append((mixed, hundredths(frame: k)))
                }
            }
            if step.moving {
                for (k, image) in images.enumerated() {
                    frames.append((image, hundredths(frame: k)))
                }
            } else {
                frames.append((images[0], step.seconds))
            }
        }
        guard
            let destination = CGImageDestinationCreateWithURL(
                url as CFURL, UTType.gif.identifier as CFString, frames.count, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationSetProperties(
            destination,
            [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        for frame in frames {
            CGImageDestinationAddImage(
                destination, frame.image,
                [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: frame.delay]]
                    as CFDictionary)
        }
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        print(url.path, "\(frames.count) frames")
    }
}
