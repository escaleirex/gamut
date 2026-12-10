import AppKit
import GamutCore

/// Reads and writes the macOS Notes app for the Notes page. Edits are saved shortly after the
/// typing stops, and before another note opens.
@MainActor
final class NotesStore {
    private let model: NotchModel
    private let queue = DispatchQueue(label: "gamut.notes")
    /// The open note as last typed; it is what a rename or a pending save works from.
    private var latest: NSAttributedString?
    private var pendingSave: Task<Void, Never>?

    init(model: NotchModel) {
        self.model = model
        model.onNotesRefresh = { [weak self] in self?.refresh() }
        model.onNoteOpen = { [weak self] in self?.open($0) }
        model.onNoteEdit = { [weak self] in self?.edit($0) }
        model.onNoteCreate = { [weak self] in self?.create() }
        model.onNoteRename = { [weak self] in self?.rename($0, to: $1) }
        model.onNoteDelete = { [weak self] in self?.delete($0) }
    }

    func refresh() {
        Task {
            let (output, error) = await run(AppleNotes.listScript)
            guard let output else {
                model.notesStatus = Self.message(error)
                return
            }
            model.notesStatus = nil
            model.appleNotes = AppleNotes.parse(rows: output)
            let selected = model.selectedNoteID
            if selected == nil || !model.appleNotes.contains(where: { $0.id == selected }) {
                if let first = model.appleNotes.first { open(first.id) } else { clearEditor() }
            }
        }
    }

    func open(_ id: String) {
        Task {
            await flush()
            model.selectedNoteID = id
            let (html, error) = await run(AppleNotes.bodyScript(id: id))
            guard let html, model.selectedNoteID == id else {
                if model.selectedNoteID == id { model.notesStatus = Self.message(error) }
                return
            }
            let (count, _) = await run(AppleNotes.attachmentsScript(id: id))
            let body = AppleNotes.attributed(html: html)
            latest = body
            model.noteBody = body
            model.noteEditable = AppleNotes.canEdit(html: html) && (Int(count ?? "0") ?? 0) == 0
            model.noteRevision += 1
        }
    }

    func edit(_ text: NSAttributedString) {
        guard model.noteEditable, let id = model.selectedNoteID else { return }
        latest = text
        if let index = model.appleNotes.firstIndex(where: { $0.id == id }) {
            model.appleNotes[index].name = AppleNotes.name(of: text)
            model.appleNotes[index].modified = Date()
        }
        pendingSave?.cancel()
        pendingSave = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            await save(id, text)
        }
    }

    func create() {
        Task {
            await flush()
            let (id, error) = await run(AppleNotes.createScript(html: "<div><br></div>"))
            guard let id, !id.isEmpty else {
                model.notesStatus = Self.message(error)
                return
            }
            model.appleNotes.insert(
                AppleNote(id: id, name: "New Note", folder: "Notes", modified: Date()), at: 0)
            open(id)
        }
    }

    func rename(_ id: String, to name: String) {
        model.renamingNoteID = nil
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        Task {
            await flush()
            let body: NSAttributedString
            if id == model.selectedNoteID, let latest {
                body = latest
            } else {
                guard let html = await run(AppleNotes.bodyScript(id: id)).0,
                    AppleNotes.canEdit(html: html)
                else { return }
                body = AppleNotes.attributed(html: html)
            }
            let renamed = AppleNotes.renamed(body, to: name)
            if let index = model.appleNotes.firstIndex(where: { $0.id == id }) {
                model.appleNotes[index].name = name
            }
            if id == model.selectedNoteID {
                latest = renamed
                model.noteBody = renamed
                model.noteRevision += 1
            }
            await save(id, renamed)
        }
    }

    func delete(_ id: String) {
        Task {
            if id == model.selectedNoteID {
                pendingSave?.cancel()
                pendingSave = nil
            }
            let (_, error) = await run(AppleNotes.deleteScript(id: id))
            if let error {
                model.notesStatus = Self.message(error)
                return
            }
            let index = model.appleNotes.firstIndex { $0.id == id }
            model.appleNotes.removeAll { $0.id == id }
            guard id == model.selectedNoteID else { return }
            let next = index.flatMap { model.appleNotes.indices.contains($0) ? $0 : nil }
            if let next = next ?? model.appleNotes.indices.last {
                open(model.appleNotes[next].id)
            } else {
                clearEditor()
            }
        }
    }

    // MARK: Helpers

    /// Saves what is waiting to be saved, now.
    private func flush() async {
        guard let pending = pendingSave else { return }
        pendingSave = nil
        pending.cancel()
        if let id = model.selectedNoteID, let latest, model.noteEditable {
            await save(id, latest)
        }
    }

    private func save(_ id: String, _ text: NSAttributedString) async {
        let (_, error) = await run(AppleNotes.saveScript(id: id, html: AppleNotes.html(from: text)))
        if let error { model.notesStatus = Self.message(error) }
    }

    private func clearEditor() {
        model.selectedNoteID = nil
        model.noteBody = nil
        latest = nil
        model.noteRevision += 1
    }

    /// The script's text, or nil and the AppleScript error number.
    private func run(_ source: String) async -> (String?, Int?) {
        await withCheckedContinuation { continuation in
            queue.async {
                var error: NSDictionary?
                let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
                if let error {
                    log.debug("notes script failed: \(error)")
                    continuation.resume(
                        returning: (nil, error[NSAppleScript.errorNumber] as? Int ?? -1))
                } else {
                    continuation.resume(returning: (result?.stringValue ?? "", nil))
                }
            }
        }
    }

    private static func message(_ error: Int?) -> String {
        error == -1743
            ? "Allow Gamut to control Notes in System Settings → Privacy & Security → Automation."
            : "Notes didn't answer. Open Notes and try again."
    }
}
