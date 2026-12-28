import PDFKit

/// An open PDF: its pages, its undo history and what is not saved yet. Panes that show the same file
/// share this, so markup made in one shows in the others and is saved once.
final class PDFFile {
    private(set) var url: URL
    private(set) var document: PDFDocument
    let undo = UndoManager()
    private(set) var isDirty = false
    private var print: Fingerprint?
    private var autosavePaused = false
    private var autosave: Timer?
    private let holders = NSHashTable<PDFPaneController>.weakObjects()

    init(_ url: URL) throws {
        print = Fingerprint(url)
        document = try Media.pdf(url)
        self.url = url
    }

    var panes: [PDFPaneController] { holders.allObjects }
    func add(_ pane: PDFPaneController) { holders.add(pane) }

    func remove(_ pane: PDFPaneController) {
        holders.remove(pane)
        guard panes.isEmpty else { return }
        autosave?.invalidate()
        undo.removeAllActions()
    }

    func moved(to url: URL) { self.url = url }

    // MARK: Markup

    func add(_ items: [(PDFAnnotation, PDFPage)]) {
        for (a, page) in items {
            a.userName = nil // PDFKit can record the name of the Mac's user here.
            page.addAnnotation(a)
        }
        changed(items.map(\.1)) { $0.remove(items) }
    }

    func remove(_ items: [(PDFAnnotation, PDFPage)]) {
        for (a, page) in items { page.removeAnnotation(a) }
        changed(items.map(\.1)) { $0.add(items) }
    }

    func setText(_ text: String, of note: PDFAnnotation) {
        let old = note.contents ?? ""
        guard text != old else { return }
        note.contents = text
        changed([note.page].compactMap { $0 }) { $0.setText(old, of: note) }
    }

    private func changed(_ pages: [PDFPage], undo action: @escaping (PDFFile) -> Void) {
        undo.registerUndo(withTarget: self, handler: action)
        for pane in panes { Set(pages).forEach(pane.pdfView.annotationsChanged(on:)) }
        isDirty = true
        autosave?.invalidate()
        guard !autosavePaused else { return }
        autosave = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
            // Wait for a note that is still being written.
            if self?.isWritingNote == false { self?.save() }
        }
    }

    private var isWritingNote: Bool { panes.contains { $0.isWritingNote } }

    // MARK: Saving

    @discardableResult
    func save() -> Bool {
        for pane in panes { pane.finishNote() }
        autosave?.invalidate()
        guard isDirty else { return true }
        do {
            let now = Fingerprint(url)
            if now != print {
                switch SaveAlerts.conflict(url, missing: now == nil) {
                case .alertFirstButtonReturn: break
                case .alertSecondButtonReturn:
                    if now == nil { closeAll() } else { try reload() }
                    return true
                default:
                    autosavePaused = true
                    return false
                }
            }
            // Read the result back before it replaces the original.
            guard let data = document.dataRepresentation(), PDFDocument(data: data)?.pageCount == document.pageCount else { throw NoteError.cannotWritePDF }
            try NoteIO.write(data, to: url)
            print = Fingerprint(url)
            isDirty = false
            autosavePaused = false
            return true
        } catch {
            autosavePaused = true
            SaveAlerts.failed(url, error)
            return false
        }
    }

    func diskChanged() {
        guard !isDirty, !isWritingNote else { return }
        let now = Fingerprint(url)
        guard now != print else { return }
        guard now != nil, (try? reload()) != nil else { return closeAll() }
    }

    private func reload() throws {
        let now = Fingerprint(url)
        document = try Media.pdf(url)
        print = now
        autosave?.invalidate()
        undo.removeAllActions()
        isDirty = false
        autosavePaused = false
        for pane in panes { pane.reload() }
    }

    private func closeAll() {
        isDirty = false
        for pane in panes { pane.close() }
    }
}
