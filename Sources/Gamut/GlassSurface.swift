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
    func glassSurface<S: Shape>(_ shape: S, fallback: Double = 0.08, tint: Color? = nil)
        -> some View
    {
        modifier(GlassSurface(shape: shape, fallback: fallback, tint: tint))
    }
}

private struct GlassSurface<S: Shape>: ViewModifier {
    let shape: S
    let fallback: Double
    let tint: Color?
    @Environment(\.stillRender) private var still

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
            if #available(macOS 26, *), !still {
                content.glassEffect(.regular.tint(tint?.opacity(0.35)), in: shape)
            } else {
                content.background(shape.fill(.white.opacity(fallback)))
            }
        #else
            content.background(shape.fill(.white.opacity(fallback)))
        #endif
    }
}
