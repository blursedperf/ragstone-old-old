import PDFKit

/// Shows one PDF with markup tools, and saves markup into the file as standard annotations.
final class PDFPaneController: NSViewController, NSMenuItemValidation {
    let pdfView = MarkupPDFView(frame: .zero)
    private lazy var bar = PDFMarkupBar(pdfView)
    private let noteEditor = PDFNotePopover()
    /// Each file has its own undo history, so undo never reaches into another tab.
    private let history = UndoManager()
    override var undoManager: UndoManager? { history }

    private(set) var url: URL?
    private var print: Fingerprint?
    private(set) var isDirty = false
    private var autosavePaused = false
    private var autosave: Timer?

    override func loadView() {
        bar.onTool = { [weak self] in self?.pdfView.tool = $0 }
        bar.onColor = { [weak self] in self?.pdfView.color = $0 }
        let root = NSView()
        for v in [bar, pdfView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
        }
        let guide = root.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: guide.topAnchor),
            bar.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            bar.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: 40),
            pdfView.topAnchor.constraint(equalTo: bar.bottomAnchor),
            pdfView.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            pdfView.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            pdfView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        view = root

        pdfView.onAdd = { [weak self] in self?.add($0) }
        pdfView.onErase = { [weak self] in self?.remove([($0, $1)]) }
        pdfView.onNote = { [weak self] in self?.editNote($0, $1, $2) }
        NotificationCenter.default.addObserver(self, selector: #selector(pageChanged), name: .PDFViewPageChanged, object: pdfView)
        NotificationCenter.default.addObserver(self, selector: #selector(unlocked), name: .PDFDocumentDidUnlock, object: nil)
    }

    // MARK: Opening and closing

    func open(_ url: URL) throws {
        loadViewIfNeeded()
        let print = Fingerprint(url)
        let document = try Media.pdf(url)
        close()
        self.url = url
        self.print = print
        pdfView.show(document, page: nil)
        updateState()
    }

    func close() {
        autosave?.invalidate()
        noteEditor.cancel()
        url = nil
        isDirty = false
        autosavePaused = false
        pdfView.document = nil
        history.removeAllActions()
        choose(.select)
    }

    func moved(to url: URL) { self.url = url }

    @objc private func unlocked() { updateState() }

    private func updateState() {
        guard let document = pdfView.document else { return }
        // Saving would drop the password, so a protected file is only for reading.
        let ok = !document.isEncrypted && document.allowsCommenting
        pdfView.canMarkUp = ok
        bar.allowMarkup(ok)
        pageChanged()
    }

    @objc private func pageChanged() {
        guard let document = pdfView.document, let page = pdfView.currentPage else { return bar.page = "" }
        bar.page = "\(document.index(for: page) + 1) of \(document.pageCount)"
    }

    // MARK: Markup

    func choose(_ tool: MarkupTool) {
        bar.tool = tool
        pdfView.tool = tool
    }

    private func add(_ items: [(PDFAnnotation, PDFPage)]) {
        for (a, page) in items {
            a.userName = nil // PDFKit can record the name of the Mac's user here.
            page.addAnnotation(a)
        }
        changed { $0.remove(items) }
    }

    private func remove(_ items: [(PDFAnnotation, PDFPage)]) {
        for (a, page) in items { page.removeAnnotation(a) }
        changed { $0.add(items) }
    }

    private func setText(_ text: String, of note: PDFAnnotation) {
        let old = note.contents ?? ""
        guard text != old else { return }
        note.contents = text
        changed { $0.setText(old, of: note) }
    }

    private func changed(undo: @escaping (PDFPaneController) -> Void) {
        history.registerUndo(withTarget: self, handler: undo)
        isDirty = true
        autosave?.invalidate()
        guard !autosavePaused else { return }
        autosave = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
            // Wait for a note that is still being written.
            if self?.noteEditor.isOpen == false { self?.save() }
        }
    }

    // The window would use its own history for a PDF, so these are answered here.
    @objc func undo(_ sender: Any?) { history.undo() }
    @objc func redo(_ sender: Any?) { history.redo() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(undo(_:)): history.canUndo
        case #selector(redo(_:)): history.canRedo
        default: true
        }
    }

    private func editNote(_ existing: PDFAnnotation?, _ page: PDFPage, _ point: NSPoint) {
        let spot = pdfView.convert(NSRect(origin: point, size: .zero).insetBy(dx: -8, dy: -8), from: page)
        noteEditor.edit(existing?.contents ?? "", at: spot, of: pdfView) { [weak self] text in
            guard let self else { return }
            if let existing { return self.setText(text, of: existing) }
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let a = PDFAnnotation(bounds: NSRect(x: point.x - 10, y: point.y - 10, width: 20, height: 20), forType: .text, withProperties: nil)
            a.contents = text
            a.color = self.pdfView.color
            self.add([(a, page)])
        }
    }

    // MARK: Saving

    @discardableResult
    func save() -> Bool {
        noteEditor.commit()
        autosave?.invalidate()
        guard let url, isDirty else { return true }
        do {
            let now = Fingerprint(url)
            if now != print {
                switch SaveAlerts.conflict(url, missing: now == nil) {
                case .alertFirstButtonReturn: break
                case .alertSecondButtonReturn:
                    if now == nil { close() } else { try open(url) }
                    return true
                default:
                    autosavePaused = true
                    return false
                }
            }
            // Read the result back before it replaces the original.
            guard let document = pdfView.document, let data = document.dataRepresentation(),
                  PDFDocument(data: data)?.pageCount == document.pageCount else { throw NoteError.cannotWritePDF }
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

    /// Returns false if the file is gone.
    func diskChanged() -> Bool {
        guard let url, !isDirty, !noteEditor.isOpen else { return true }
        let now = Fingerprint(url)
        guard now != print else { return true }
        let page = pdfView.currentPage.flatMap { pdfView.document?.index(for: $0) }
        guard now != nil, (try? open(url)) != nil else { return false }
        if let page, let target = pdfView.document?.page(at: page) { pdfView.go(to: target) }
        return true
    }
}
