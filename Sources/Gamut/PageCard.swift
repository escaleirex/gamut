import SwiftUI

/// The rounded tile every page of the island puts its content in.
struct PageCard<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.85))
                .labelStyle(.titleAndIcon)
            content
        }
        .padding(12)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.07)))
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
