import PDFKit

/// Shows one PDF with markup tools, and saves markup into the file as standard annotations.
final class PDFPaneController: NSViewController, NSMenuItemValidation {
    let pdfView = MarkupPDFView(frame: .zero)
    private lazy var bar = PDFMarkupBar(pdfView)
    private let noteEditor = PDFNotePopover()
    private(set) var file: PDFFile?
    var url: URL? { file?.url }
    var isDirty: Bool { file?.isDirty ?? false }
    /// Each file has its own undo history, so undo never reaches into another tab.
    override var undoManager: UndoManager? { file?.undo }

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

        pdfView.onAdd = { [weak self] in self?.file?.add($0) }
        pdfView.onErase = { [weak self] in self?.file?.remove([($0, $1)]) }
        pdfView.onNote = { [weak self] in self?.editNote($0, $1, $2) }
        NotificationCenter.default.addObserver(self, selector: #selector(pageChanged), name: .PDFViewPageChanged, object: pdfView)
        NotificationCenter.default.addObserver(self, selector: #selector(unlocked), name: .PDFDocumentDidUnlock, object: nil)
    }

    // MARK: Opening and closing

    /// If the PDF is open in another pane, `shared` is what that pane has.
    func open(_ url: URL, sharing shared: PDFFile? = nil) throws {
        loadViewIfNeeded()
        let file = try shared ?? PDFFile(url)
        close()
        self.file = file
        file.add(self)
        pdfView.show(file.document, page: nil)
        updateState()
    }

    func close() {
        noteEditor.cancel()
        file?.remove(self)
        file = nil
        pdfView.document = nil
        choose(.select)
    }

    func moved(to url: URL) { file?.moved(to: url) }

    /// The file was changed by another app.
    func reload() {
        guard let file else { return }
        let page = pageNumber
        choose(.select)
        pdfView.show(file.document, page: nil)
        updateState()
        pageNumber = page
    }

    /// Counted from 0.
    var pageNumber: Int? {
        get { pdfView.currentPage.flatMap { pdfView.document?.index(for: $0) } }
        set { if let newValue, let page = pdfView.document?.page(at: newValue) { pdfView.go(to: page) } }
    }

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

    // The window would use its own history for a PDF, so these are answered here.
    @objc func undo(_ sender: Any?) { file?.undo.undo() }
    @objc func redo(_ sender: Any?) { file?.undo.redo() }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(undo(_:)): file?.undo.canUndo ?? false
        case #selector(redo(_:)): file?.undo.canRedo ?? false
        default: true
        }
    }

    private func editNote(_ existing: PDFAnnotation?, _ page: PDFPage, _ point: NSPoint) {
        let spot = pdfView.convert(NSRect(origin: point, size: .zero).insetBy(dx: -8, dy: -8), from: page)
        noteEditor.edit(existing?.contents ?? "", at: spot, of: pdfView) { [weak self] text in
            guard let self else { return }
            if let existing { return self.file?.setText(text, of: existing) ?? () }
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let a = PDFAnnotation(bounds: NSRect(x: point.x - 10, y: point.y - 10, width: 20, height: 20), forType: .text, withProperties: nil)
            a.contents = text
            a.color = self.pdfView.color
            self.file?.add([(a, page)])
        }
    }

    var isWritingNote: Bool { noteEditor.isOpen }
    func finishNote() { noteEditor.commit() }

    // MARK: Saving

    @discardableResult
    func save() -> Bool { file?.save() ?? true }

    func diskChanged() { file?.diskChanged() }
}
