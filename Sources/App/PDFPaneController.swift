import PDFKit

enum MarkupTool: Int, CaseIterable {
    case select, highlight, underline, strikeOut, draw, note, erase

    var label: (symbol: String, name: String) {
        switch self {
        case .select: ("cursorarrow", "Select")
        case .highlight: ("highlighter", "Highlight text")
        case .underline: ("underline", "Underline text")
        case .strikeOut: ("strikethrough", "Strike through text")
        case .draw: ("pencil.tip", "Draw")
        case .note: ("note.text", "Add a note")
        case .erase: ("eraser", "Erase markup")
        }
    }
}

/// A PDF view that turns selections and mouse movements into markup.
final class MarkupPDFView: SafePDFView {
    static let markupTypes: Set<String> = ["Highlight", "Underline", "StrikeOut", "Ink", "Text"]

    var tool = MarkupTool.select { didSet { markSelection() } }
    var color = NSColor.systemYellow
    var canMarkUp = false
    var onAdd: ([(PDFAnnotation, PDFPage)]) -> Void = { _ in }
    var onErase: (PDFAnnotation, PDFPage) -> Void = { _, _ in }
    var onNote: (PDFAnnotation?, PDFPage, NSPoint) -> Void = { _, _, _ in }

    private var stroke: (page: PDFPage, points: [NSPoint])?
    private let preview = CAShapeLayer()

    override func mouseDown(with event: NSEvent) {
        guard canMarkUp, let (page, point) = location(event) else { return super.mouseDown(with: event) }
        let hit = page.annotations.last { Self.markupTypes.contains($0.type ?? "") && $0.bounds.insetBy(dx: -3, dy: -3).contains(point) }
        switch tool {
        case .draw:
            stroke = (page, [point])
        case .erase:
            if let hit { onErase(hit, page) }
        case .note:
            onNote(hit?.type == "Text" ? hit : nil, page, point)
        default:
            if hit?.type == "Text" { return onNote(hit, page, point) }
            super.mouseDown(with: event)
            // PDFKit may have followed the whole drag already.
            if NSEvent.pressedMouseButtons & 1 == 0 { markSelection() }
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard var s = stroke else {
            if tool != .erase, tool != .note { super.mouseDragged(with: event) }
            return
        }
        s.points.append(convert(convert(event.locationInWindow, from: nil), to: s.page))
        stroke = s
        showPreview()
    }

    override func mouseUp(with event: NSEvent) {
        guard let s = stroke else {
            super.mouseUp(with: event)
            return markSelection()
        }
        stroke = nil
        preview.removeFromSuperlayer()
        if let ink = Self.ink(s.points, color) { onAdd([(ink, s.page)]) }
    }

    /// Applies the chosen text tool to the selected text.
    func markSelection() {
        let type: PDFAnnotationSubtype
        switch tool {
        case .highlight: type = .highlight
        case .underline: type = .underline
        case .strikeOut: type = .strikeOut
        default: return
        }
        guard canMarkUp, let selection = currentSelection, selection.string?.isEmpty == false else { return }
        var added: [(PDFAnnotation, PDFPage)] = []
        for line in selection.selectionsByLine() {
            for page in line.pages {
                let bounds = line.bounds(for: page)
                guard bounds.width > 0.5, bounds.height > 0.5 else { continue }
                let a = PDFAnnotation(bounds: bounds, forType: type, withProperties: nil)
                a.color = type == .highlight ? color.withAlphaComponent(0.5) : color
                added.append((a, page))
            }
        }
        clearSelection()
        if !added.isEmpty { onAdd(added) }
    }

    static func ink(_ points: [NSPoint], _ color: NSColor) -> PDFAnnotation? {
        guard points.count > 1 else { return nil }
        let path = NSBezierPath()
        path.move(to: points[0])
        for p in points.dropFirst() { path.line(to: p) }
        let bounds = path.bounds.insetBy(dx: -3, dy: -3)
        // An ink path is measured from the corner of its annotation.
        path.transform(using: AffineTransform(translationByX: -bounds.minX, byY: -bounds.minY))
        let a = PDFAnnotation(bounds: bounds, forType: .ink, withProperties: nil)
        let border = PDFBorder()
        border.lineWidth = 2
        a.border = border
        a.color = color
        a.add(path)
        return a
    }

    private func showPreview() {
        guard let s = stroke else { return }
        wantsLayer = true
        let path = CGMutablePath()
        path.addLines(between: s.points.map { convert($0, from: s.page) })
        preview.path = path
        preview.strokeColor = color.cgColor
        preview.fillColor = nil
        preview.lineWidth = 2 * scaleFactor
        preview.lineCap = .round
        preview.zPosition = 1_000
        if preview.superlayer == nil { layer?.addSublayer(preview) }
    }
}

/// Shows one PDF with markup tools, and saves markup into the file as standard annotations.
final class PDFPaneController: NSViewController, NSPopoverDelegate {
    private static let colors: [(name: String, color: NSColor)] = [
        ("Yellow", .systemYellow), ("Green", .systemGreen), ("Blue", .systemBlue), ("Red", .systemRed), ("Black", .black),
    ]

    let pdfView = MarkupPDFView(frame: .zero)
    private let tools = NSSegmentedControl()
    private let colorButton = NSPopUpButton()
    private let pageLabel = NSTextField(labelWithString: "")
    private let notice = NSTextField(labelWithString: "")

    private(set) var url: URL?
    private var print: Fingerprint?
    private(set) var isDirty = false
    private var autosavePaused = false
    private var autosave: Timer?
    /// Finishes the note being written, if there is one.
    private var commitNote: (() -> Void)?
    private var popover: NSPopover?

    override func loadView() {
        tools.segmentCount = MarkupTool.allCases.count
        tools.trackingMode = .selectOne
        for tool in MarkupTool.allCases {
            tools.setImage(NSImage(systemSymbolName: tool.label.symbol, accessibilityDescription: tool.label.name), forSegment: tool.rawValue)
            tools.setToolTip(tool.label.name, forSegment: tool.rawValue)
        }
        tools.target = self
        tools.action = #selector(toolChanged)
        for (name, color) in Self.colors {
            colorButton.addItem(withTitle: name)
            colorButton.lastItem?.image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { r in
                color.setFill()
                NSBezierPath(ovalIn: r).fill()
                return true
            }
        }
        colorButton.setAccessibilityLabel("Markup colour")
        colorButton.target = self
        colorButton.action = #selector(colorChanged)
        func button(_ symbol: String, _ name: String, _ action: Selector, _ target: AnyObject) -> NSButton {
            let b = NSButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: name)!, target: target, action: action)
            b.toolTip = name
            return b
        }
        notice.textColor = .secondaryLabelColor
        notice.lineBreakMode = .byTruncatingTail
        notice.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        pageLabel.textColor = .secondaryLabelColor
        pageLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)

        let bar = NSStackView()
        bar.setViews([tools, colorButton, notice], in: .leading)
        bar.setViews([pageLabel,
                      button("chevron.up", "Previous page", #selector(PDFView.goToPreviousPage(_:)), pdfView),
                      button("chevron.down", "Next page", #selector(PDFView.goToNextPage(_:)), pdfView),
                      button("minus.magnifyingglass", "Zoom out", #selector(PDFView.zoomOut(_:)), pdfView),
                      button("plus.magnifyingglass", "Zoom in", #selector(PDFView.zoomIn(_:)), pdfView)], in: .trailing)
        bar.edgeInsets = NSEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)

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
        commitNote = nil
        popover?.close()
        popover = nil
        url = nil
        isDirty = false
        autosavePaused = false
        pdfView.document = nil
        view.window?.undoManager?.removeAllActions()
        tools.selectedSegment = 0
        pdfView.tool = .select
    }

    func moved(to url: URL) { self.url = url }

    @objc private func unlocked() { updateState() }

    private func updateState() {
        guard let document = pdfView.document else { return }
        // Saving would drop the password, so a protected file is only for reading.
        let ok = !document.isEncrypted && document.allowsCommenting
        pdfView.canMarkUp = ok
        tools.isEnabled = ok
        colorButton.isEnabled = ok
        notice.stringValue = ok ? "" : "Protected PDF: view only"
        pageChanged()
    }

    @objc private func pageChanged() {
        guard let document = pdfView.document, let page = pdfView.currentPage else { return pageLabel.stringValue = "" }
        pageLabel.stringValue = "\(document.index(for: page) + 1) of \(document.pageCount)"
    }

    // MARK: Markup

    @objc private func toolChanged() { choose(MarkupTool(rawValue: tools.selectedSegment) ?? .select) }

    func choose(_ tool: MarkupTool) {
        tools.selectedSegment = tool.rawValue
        pdfView.tool = tool
    }

    @objc private func colorChanged() { pdfView.color = Self.colors[max(0, colorButton.indexOfSelectedItem)].color }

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
        view.window?.undoManager?.registerUndo(withTarget: self, handler: undo)
        isDirty = true
        autosave?.invalidate()
        guard !autosavePaused else { return }
        autosave = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
            // Wait for a note that is still being written.
            if self?.commitNote == nil { self?.save() }
        }
    }

    private func editNote(_ existing: PDFAnnotation?, _ page: PDFPage, _ point: NSPoint) {
        commitNote?()
        popover?.close()
        let text = PrivateTextView(frame: NSRect(x: 0, y: 0, width: 260, height: 120))
        text.harden()
        text.allowsUndo = true
        text.font = .systemFont(ofSize: 13)
        text.textContainerInset = NSSize(width: 6, height: 8)
        text.string = existing?.contents ?? ""
        text.setAccessibilityLabel("Note")
        let scroll = NSScrollView(frame: text.frame)
        scroll.documentView = text
        scroll.hasVerticalScroller = true
        let holder = NSViewController()
        holder.view = scroll
        let p = NSPopover()
        p.contentViewController = holder
        p.contentSize = scroll.frame.size
        p.behavior = .transient
        p.delegate = self
        commitNote = { [weak self] in
            guard let self else { return }
            self.commitNote = nil
            if let existing { return self.setText(text.string, of: existing) }
            guard !text.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            let a = PDFAnnotation(bounds: NSRect(x: point.x - 10, y: point.y - 10, width: 20, height: 20), forType: .text, withProperties: nil)
            a.contents = text.string
            a.color = self.pdfView.color
            self.add([(a, page)])
        }
        popover = p
        let spot = pdfView.convert(NSRect(origin: point, size: .zero).insetBy(dx: -8, dy: -8), from: page)
        p.show(relativeTo: spot, of: pdfView, preferredEdge: .maxY)
        text.window?.makeFirstResponder(text)
    }

    func popoverWillClose(_ notification: Notification) {
        guard (notification.object as? NSPopover) === popover else { return }
        commitNote?()
    }

    // MARK: Saving

    @discardableResult
    func save() -> Bool {
        commitNote?()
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
        guard let url, !isDirty, commitNote == nil else { return true }
        let now = Fingerprint(url)
        guard now != print else { return true }
        let page = pdfView.currentPage.flatMap { pdfView.document?.index(for: $0) }
        guard now != nil, (try? open(url)) != nil else { return false }
        if let page, let target = pdfView.document?.page(at: page) { pdfView.go(to: target) }
        return true
    }
}
