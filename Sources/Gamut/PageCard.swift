import SwiftUI

/// The rounded tile every page of the island puts its content in.
struct PageCard<Content: View, Accessory: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let content: Content
    /// Sits at the trailing end of the title row.
    @ViewBuilder var accessory: Accessory

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Label(title, systemImage: symbol)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .labelStyle(.titleAndIcon)
                    .lineLimit(1)
                Spacer(minLength: 0)
                accessory
            }
            content
        }
        .padding(12)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassSurface(RoundedRectangle(cornerRadius: 14, style: .continuous), fallback: 0.07)
    }
}

extension PageCard where Accessory == EmptyView {
    init(title: String, symbol: String, @ViewBuilder content: () -> Content) {
        self.init(title: title, symbol: symbol, content: content, accessory: { EmptyView() })
    }
}

/// A scroll view that previews can draw: `ImageRenderer` shows a 🚫 for `ScrollView`.
struct PageScroll<Content: View>: View {
    let still: Bool
    @ViewBuilder let content: Content

    var body: some View {
        if still {
            content.frame(maxHeight: .infinity, alignment: .top)
        } else {
            ScrollView { content }.scrollIndicators(.never)
        }
    }
}
