import CoreGraphics
import GamutCore
import SwiftUI

private struct NotchGeometryKey: EnvironmentKey {
    static let defaultValue = NotchGeometry(
        screenFrame: CGRect(x: 0, y: 0, width: 1440, height: 900), topLeftArea: nil,
        topRightArea: nil)
}

extension EnvironmentValues {
    /// The display this island is on; each display has its own.
    var notchGeometry: NotchGeometry {
        get { self[NotchGeometryKey.self] }
        set { self[NotchGeometryKey.self] = newValue }
    }
}

struct NotchRootView: View {
    let model: NotchModel
    /// The display this view is for; nil is the model's own (previews).
    var display: CGDirectDisplayID?
    var displayGeometry: NotchGeometry?

    private var geometry: NotchGeometry { displayGeometry ?? model.geometry }
    private var mode: NotchMode {
        model.mode.shown(
            onActiveDisplay: display == nil || display == model.activeDisplay,
            resting: model.restingMode)
    }
    private var size: CGSize {
        NotchLayout.size(
            for: mode, geometry: geometry, lyrics: model.lyrics != nil,
            statusEar: model.statusEarWidth, statusPill: model.statusPillWidth,
            compactExtra: model.compactExtraWidth, compactPill: model.compactPillWidth,
            dictationRows: model.dictationRows, agentsBody: model.agentsBody)
    }
    /// How far the island's top corners flare out into the screen edge, like a notch's shoulders.
    private var flare: CGFloat {
        geometry.hasHardwareNotch && mode != .hidden ? NotchShape.flare : 0
    }
    private var shape: NotchShape {
        let radius = NotchLayout.bottomRadius(for: mode, dictationRows: model.dictationRows)
        return NotchShape(
            radius: radius, flare: flare, topRadius: geometry.hasHardwareNotch ? 0 : radius)
    }

    var body: some View {
        ZStack(alignment: .top) {
            shape.fill(.black)
            content
                .environment(\.stillRender, model.renderingStill)
                .padding(.horizontal, flare)
                .transition(
                    model.renderingStill
                        ? .identity : .opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
        }
        .environment(\.notchGeometry, geometry)
        .frame(width: size.width + 2 * flare, height: size.height)
        .clipShape(shape)
        .shadow(
            color: .black.opacity(
                [.hidden, .compact, .status].contains(mode) ? 0 : 0.35),
            radius: 18, y: 8
        )
        // Without a hardware notch the hidden island would be a visible black pill.
        .opacity(mode == .hidden && !geometry.hasHardwareNotch ? 0 : 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Stills must show the settled state, not the first frame of a transition.
        .animation(
            model.renderingStill ? nil : .spring(response: 0.3, dampingFraction: 0.82),
            value: mode
        )
        .animation(
            model.renderingStill ? nil : .spring(response: 0.3, dampingFraction: 0.82),
            value: model.statusEarWidth + model.compactExtraWidth + model.statusPillWidth
                + model.compactPillWidth
        )
        // The island opens downward as the words arrive, and settles when they are done.
        .animation(
            model.renderingStill ? nil : .spring(response: 0.34, dampingFraction: 0.86),
            value: model.dictationRows
        )
        // The list's island grows and shrinks with its rows.
        .animation(
            model.renderingStill ? nil : .spring(response: 0.3, dampingFraction: 0.86),
            value: model.agentsBody)
    }

    @ViewBuilder private var content: some View {
        switch mode {
        case .hidden:
            Color.clear
        case .status:
            StatusView(model: model)
        case .compact:
            CompactMusicView(model: model)
        case .expanded:
            ExpandedMusicView(model: model)
        case .agents:
            if model.settings.privacyMode {
                PrivacyPanel(model: model)
            } else {
                AgentsPanelView(model: model)
            }
        case .permission:
            PermissionView(model: model)
        case .dictating:
            DictationView(model: model)
        }
    }
}

private struct PrivacyPanel: View {
    let model: NotchModel

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "eye.slash").font(.system(size: 21))
            Text("Agent details are hidden").font(.system(size: 14, weight: .semibold))
            Button("Show Agent Details") { model.settings.privacyMode = false }
        }
        .foregroundStyle(.white.opacity(0.8))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The island: a rounded body whose top corners flare outward, so it grows out of the screen
/// edge instead of hanging from it. Without a notch the top corners are plain and round.
struct NotchShape: Shape {
    static let flare: CGFloat = 12

    var radius: CGFloat
    var flare: CGFloat
    var topRadius: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(radius, .init(flare, topRadius)) }
        set {
            (radius, flare, topRadius) = (
                newValue.first, newValue.second.first, newValue.second.second
            )
        }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let f = min(flare, h / 2)
        let r = max(0, min(radius, (w - 2 * f) / 2, h - f))
        let t = min(topRadius, r)
        var path = Path()
        if f > 0 {
            path.move(to: .zero)
            path.addArc(
                tangent1End: CGPoint(x: f, y: 0), tangent2End: CGPoint(x: f, y: f), radius: f)
        } else {
            path.move(to: CGPoint(x: t, y: 0))
            path.addArc(tangent1End: .zero, tangent2End: CGPoint(x: 0, y: t), radius: t)
        }
        path.addArc(
            tangent1End: CGPoint(x: f, y: h), tangent2End: CGPoint(x: f + r, y: h), radius: r)
        path.addArc(
            tangent1End: CGPoint(x: w - f, y: h), tangent2End: CGPoint(x: w - f, y: h - r),
            radius: r)
        if f > 0 {
            path.addArc(
                tangent1End: CGPoint(x: w - f, y: 0), tangent2End: CGPoint(x: w, y: 0), radius: f)
        } else {
            path.addArc(
                tangent1End: CGPoint(x: w, y: 0), tangent2End: CGPoint(x: w - t, y: 0), radius: t)
        }
        path.closeSubpath()
        return path
    }
}
