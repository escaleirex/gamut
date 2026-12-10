import SwiftUI

private struct StillRenderKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while a preview image is drawn: glass needs a live window behind it.
    var stillRender: Bool {
        get { self[StillRenderKey.self] }
        set { self[StillRenderKey.self] = newValue }
    }
}

extension View {
    /// A Liquid Glass surface where the system has it (macOS 26), a faint white fill elsewhere.
    func glassSurface<S: Shape>(
        _ shape: S, fallback: Double = 0.08, fallbackColor: Color = .white, tint: Color? = nil,
        tintOpacity: Double = 0.35
    ) -> some View {
        modifier(
            GlassSurface(
                shape: shape, fallback: fallback, fallbackColor: fallbackColor, tint: tint,
                tintOpacity: tintOpacity))
    }
}

enum Glass {
    /// Whether `glassSurface` draws real glass (macOS 26 and later, not in a preview image).
    static func isAvailable(still: Bool) -> Bool {
        #if compiler(>=6.2)
            if #available(macOS 26, *) { return !still }
        #endif
        return false
    }
}

private struct GlassSurface<S: Shape>: ViewModifier {
    let shape: S
    let fallback: Double
    let fallbackColor: Color
    let tint: Color?
    let tintOpacity: Double
    @Environment(\.stillRender) private var still

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
            if #available(macOS 26, *), !still {
                content.glassEffect(.regular.tint(tint?.opacity(tintOpacity)), in: shape)
            } else {
                content.background(shape.fill(fallbackColor.opacity(fallback)))
            }
        #else
            content.background(shape.fill(fallbackColor.opacity(fallback)))
        #endif
    }
}
