import AppKit
import GamutCore
import SwiftUI

/// The logo of the provider behind an account, tinted with the color the user gave it.
struct ProviderMark: View {
    let driver: String
    var tint: Color?
    var size: CGFloat = 12

    var body: some View {
        mark.frame(width: size, height: size)
    }

    @ViewBuilder private var mark: some View {
        if let image = Self.image(driver) {
            Image(nsImage: image).renderingMode(.template).resizable().scaledToFit()
                .foregroundStyle(color)
        } else {
            Image(systemName: "cpu").font(.system(size: size, weight: .semibold))
                .foregroundStyle(color)
        }
    }

    private static var cache: [String: NSImage] = [:]

    /// The LobeHub mark as a template image, so it takes the account's color.
    private static func image(_ driver: String) -> NSImage? {
        if let cached = cache[driver] { return cached }
        guard let svg = ProviderIcons.svg[driver], let image = NSImage(data: Data(svg.utf8))
        else { return nil }
        image.isTemplate = true
        cache[driver] = image
        return image
    }

    private var color: Color { tint ?? Self.brand(driver) }

    /// The provider's own color, used when the user hasn't picked one.
    nonisolated static func brand(_ driver: String) -> Color {
        switch driver {
        case "claudeAgent": Color(hex: 0xD97757)
        case "codex": Color(hex: 0x10A37F)
        case "antigravity": Color(hex: 0x4285F4)
        case "gemini": Color(hex: 0x8E75F2)
        default: .white.opacity(0.6)
        }
    }
}

extension ProviderInstance {
    var tint: Color { accentRGB.map { Color(hex: $0) } ?? ProviderMark.brand(driver) }
}
