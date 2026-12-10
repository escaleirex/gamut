import SwiftUI

/// A row of tabs on a glass bar with a tinted glass highlight: click a tab, or drag the
/// highlight along the bar and let go over one. Every segmented choice in the island uses it.
struct GlassTabs<Value: Hashable, Label: View>: View {
    let values: [Value]
    let selection: Value
    var tint: Color = Brand.lavender
    let select: (Value) -> Void
    /// A tab's content, padded: the highlight is as big as it.
    @ViewBuilder let label: (Value) -> Label

    @Namespace private var highlight
    @Environment(\.stillRender) private var still
    /// Each bar names its own space, so two on screen never read each other's frames.
    @State private var space = UUID()
    /// Where each tab sits in the bar, to follow a pointer dragged across it.
    @State private var frames: [Value: CGRect] = [:]
    /// The pointer's x in the bar while the highlight is being dragged along it.
    @State private var dragX: CGFloat?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(values, id: \.self) { item($0) }
        }
        .padding(3)
        // Behind the labels, above the bar's own surface.
        .background(alignment: .topLeading) {
            if let dragX, let pill = dragPill(at: dragX) {
                highlightPill
                    .frame(width: pill.width, height: pill.height)
                    .scaleEffect(1.08)
                    .offset(x: pill.minX, y: pill.minY)
                    .allowsHitTesting(false)
            }
        }
        .glassSurface(Capsule(), fallback: 0.08)
        .coordinateSpace(name: space)
        // The highlight follows the pointer; the tab under it opens on release, so nothing
        // reflows under the pointer mid-drag.
        .simultaneousGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .named(space))
                .onChanged { drag in
                    if dragX == nil {
                        withAnimation(.spring(duration: 0.25, bounce: 0.3)) {
                            dragX = drag.location.x
                        }
                    } else {
                        dragX = drag.location.x
                    }
                }
                .onEnded { drag in
                    let target = nearest(to: drag.location.x)
                    withAnimation(.spring(duration: 0.35, bounce: 0.2)) {
                        dragX = nil
                        if let target, target != selection { select(target) }
                    }
                }
        )
        // A drag cut short by the island closing must not leave the highlight floating.
        .onDisappear { dragX = nil }
        .animation(.snappy(duration: 0.28), value: selection)
    }

    private func item(_ value: Value) -> some View {
        let highlighted = value == selection && dragX == nil
        return Button {
            withAnimation(.snappy(duration: 0.2)) { select(value) }
        } label: {
            label(value)
                .foregroundStyle(
                    highlighted
                        ? (Glass.isAvailable(still: still) ? .white : .black) : .white.opacity(0.7)
                )
                .background {
                    if highlighted { highlightPill }
                }
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .named(space))
                } action: {
                    frames[value] = $0
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.notch)
    }

    /// Our own tint under clear glass: the system's tinted glass goes grey while the panel
    /// isn't the key window, which is most of the time.
    private var highlightPill: some View {
        Capsule()
            .fill(tint.opacity(Glass.isAvailable(still: still) ? 0.6 : 1))
            .glassSurface(Capsule(), fallback: 0)
            .matchedGeometryEffect(id: "highlight", in: highlight)
    }

    /// The tabs left to right, with their frames.
    private var placed: [(value: Value, frame: CGRect)] {
        values.compactMap { value in frames[value].map { (value, $0) } }
    }

    private func nearest(to x: CGFloat) -> Value? {
        placed.min { abs($0.frame.midX - x) < abs($1.frame.midX - x) }?.value
    }

    /// The dragged highlight: centred on the pointer, as wide as the tab under it, blending
    /// between neighbours' widths so it grows and shrinks smoothly on the way.
    private func dragPill(at x: CGFloat) -> CGRect? {
        let tabs = placed
        guard let first = tabs.first, let last = tabs.last else { return nil }
        let center = min(max(x, first.frame.midX), last.frame.midX)
        var width = first.frame.width
        for (left, right) in zip(tabs, tabs.dropFirst())
        where center >= left.frame.midX && center <= right.frame.midX {
            let t = (center - left.frame.midX) / max(right.frame.midX - left.frame.midX, 1)
            width = left.frame.width + (right.frame.width - left.frame.width) * t
        }
        return CGRect(
            x: center - width / 2, y: first.frame.minY, width: width, height: first.frame.height)
    }
}
