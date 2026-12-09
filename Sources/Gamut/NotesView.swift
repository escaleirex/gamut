import GamutCore
import SwiftUI

/// A scratchpad that is always one hover away; what you type is kept between launches.
struct NotesView: View {
    let model: NotchModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Notes").font(.system(size: 15, weight: .bold))
                Spacer()
                Text(count).font(.system(size: 11)).foregroundStyle(.white.opacity(0.4))
            }
            editor
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(.white.opacity(0.07)))
        }
        .foregroundStyle(.white)
    }

    private var count: String {
        let words = model.notes.split(whereSeparator: \.isWhitespace).count
        return words == 1 ? "1 word" : "\(words) words"
    }

    /// `ImageRenderer` can't draw a text editor, so previews get the text itself.
    @ViewBuilder private var editor: some View {
        if model.renderingStill {
            Text(model.notes).font(.system(size: 13)).frame(
                maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            TextEditor(text: Binding(get: { model.notes }, set: { model.notes = $0 }))
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .onChange(of: model.notes) { _, text in
                    do {
                        try FileManager.default.createDirectory(
                            at: GamutPaths.supportDirectory, withIntermediateDirectories: true)
                        try text.write(to: GamutPaths.notes, atomically: true, encoding: .utf8)
                    } catch {
                        log.error("saving notes failed: \(error)")
                    }
                }
        }
    }
}
