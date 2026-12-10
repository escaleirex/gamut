import GamutCore
import SwiftUI

/// The notes of the macOS Notes app: the list on the left, the open note on the right, in rich
/// text with Notes' own styles. Create, rename and delete from the list.
struct NotesView: View {
    let model: NotchModel
    @State private var editor = NoteEditorController()

    var body: some View {
        HStack(spacing: 14) {
            sidebar.frame(width: 196)
            Rectangle().fill(.white.opacity(0.08)).frame(width: 1)
            page
        }
        .foregroundStyle(.white)
        .task { model.onNotesRefresh() }
    }

    // MARK: List

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Notes").font(.system(size: 15, weight: .bold))
                Text("\(model.appleNotes.count)")
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.35))
                Spacer()
                Button(action: model.onNoteCreate) {
                    Image(systemName: "square.and.pencil").font(
                        .system(size: 12, weight: .semibold)
                    )
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: 24, height: 24).contentShape(Rectangle())
                }
                .buttonStyle(.notch)
                .help("New note")
            }
            PageScroll(still: model.renderingStill) {
                LazyVStack(spacing: 2) {
                    ForEach(model.appleNotes) { note in NoteRow(model: model, note: note) }
                }
            }
        }
    }

    // MARK: Editor

    @ViewBuilder private var page: some View {
        if let status = model.notesStatus, model.noteBody == nil {
            Text(status).font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let body = model.noteBody {
            VStack(alignment: .leading, spacing: 8) {
                if model.noteEditable {
                    FormatBar(editor: editor)
                } else {
                    readOnly
                }
                if model.renderingStill {
                    Text(AttributedString(body)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    RichNoteEditor(
                        text: body, revision: model.noteRevision, editable: model.noteEditable,
                        controller: editor, onChange: model.onNoteEdit)
                }
            }
        } else {
            Text(model.appleNotes.isEmpty ? "No notes yet. Make one with the pen." : "")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var readOnly: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill").font(.system(size: 10))
            Text("Pictures or tables in this note: edit it in Notes.")
            Spacer()
            Button("Open Notes") {
                if let url = NSWorkspace.shared.urlForApplication(
                    withBundleIdentifier: AppleNotes.bundleID)
                {
                    NSWorkspace.shared.openApplication(at: url, configuration: .init())
                }
            }
            .buttonStyle(.plain).foregroundStyle(Brand.amber)
        }
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(.white.opacity(0.5))
        .frame(height: 26)
    }
}

/// One note in the list: its name, when it changed, and Rename / Delete on hover.
private struct NoteRow: View {
    let model: NotchModel
    let note: AppleNote
    @State private var hovering = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    private var selected: Bool { model.selectedNoteID == note.id }

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                if model.renamingNoteID == note.id {
                    TextField("Name", text: $draft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5, weight: .semibold))
                        .focused($focused)
                        .onSubmit { model.onNoteRename(note.id, draft) }
                        .onExitCommand { model.renamingNoteID = nil }
                        .onAppear {
                            draft = note.name
                            focused = true
                        }
                } else {
                    Text(note.name).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
                }
                Text(subtitle).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.4))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if (hovering || selected) && !model.renderingStill { menu }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(.white.opacity(selected ? 0.12 : hovering ? 0.05 : 0))
        )
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { if !selected { model.onNoteOpen(note.id) } }
        .contextMenu { actions }
    }

    private var subtitle: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: note.modified, relativeTo: Date()) + " · "
            + note.folder
    }

    private var menu: some View {
        Menu {
            actions
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 20, height: 20).contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    @ViewBuilder private var actions: some View {
        Button("Rename") { model.renamingNoteID = note.id }
        Button("Delete", role: .destructive) { model.onNoteDelete(note.id) }
    }
}

/// Notes' paragraph styles, then bold, italic, underline, strikethrough and bullets.
private struct FormatBar: View {
    let editor: NoteEditorController
    @Environment(\.stillRender) private var still

    var body: some View {
        HStack(spacing: 2) {
            // ImageRenderer can't draw a menu.
            if still {
                Text("Aa").font(.system(size: 13, weight: .semibold)).frame(width: 32, height: 26)
            } else {
                Menu {
                    Button("Title") { editor.textView?.apply(.title) }
                    Button("Heading") { editor.textView?.apply(.heading) }
                    Button("Body") { editor.textView?.apply(.body) }
                } label: {
                    Text("Aa").font(.system(size: 13, weight: .semibold))
                        .frame(width: 32, height: 26).contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Paragraph style")
            }
            divider
            button("bold", help: "Bold (⌘B)") { editor.textView?.toggle(.boldFontMask) }
            button("italic", help: "Italic (⌘I)") { editor.textView?.toggle(.italicFontMask) }
            button("underline", help: "Underline (⌘U)") { editor.textView?.toggle(.underlineStyle) }
            button("strikethrough", help: "Strikethrough") {
                editor.textView?.toggle(.strikethroughStyle)
            }
            divider
            button("list.bullet", help: "Bulleted list") { editor.textView?.toggleList() }
            Spacer()
        }
        .foregroundStyle(.white.opacity(0.75))
        .frame(height: 26)
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.12)).frame(width: 1, height: 14).padding(.horizontal, 4)
    }

    private func button(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
                .frame(width: 28, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.notch)
        .help(help)
    }
}
