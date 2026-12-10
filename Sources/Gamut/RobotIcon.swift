import AppKit

/// A small robot head for the Sessions tab; SF Symbols has none. A template image, so it takes
/// the colour of the text around it.
@MainActor enum RobotIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { _ in
            NSColor.black.setFill()
            // Antenna, head and ears.
            NSBezierPath(ovalIn: NSRect(x: 5.8, y: 11.4, width: 2.4, height: 2.4)).fill()
            NSBezierPath(rect: NSRect(x: 6.5, y: 10, width: 1, height: 1.6)).fill()
            NSBezierPath(
                roundedRect: NSRect(x: 1.8, y: 1.5, width: 10.4, height: 8.6), xRadius: 2.6,
                yRadius: 2.6
            ).fill()
            NSBezierPath(
                roundedRect: NSRect(x: 0, y: 4.2, width: 1.4, height: 3.4), xRadius: 0.7,
                yRadius: 0.7
            ).fill()
            NSBezierPath(
                roundedRect: NSRect(x: 12.6, y: 4.2, width: 1.4, height: 3.4), xRadius: 0.7,
                yRadius: 0.7
            ).fill()
            // Eyes and mouth cut out of the head.
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(ovalIn: NSRect(x: 3.9, y: 5.9, width: 2.1, height: 2.1)).fill()
            NSBezierPath(ovalIn: NSRect(x: 8.0, y: 5.9, width: 2.1, height: 2.1)).fill()
            NSBezierPath(
                roundedRect: NSRect(x: 4.8, y: 3.2, width: 4.4, height: 1), xRadius: 0.5,
                yRadius: 0.5
            ).fill()
            return true
        }
        image.isTemplate = true
        return image
    }()
}
