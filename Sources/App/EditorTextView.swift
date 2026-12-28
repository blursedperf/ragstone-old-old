import AppKit

final class EditorTextView: PrivateTextView {
    var onFocusOrMouseUp: () -> Void = {}
    /// Files dropped on the text, and where.
    var onDropFiles: ([URL], Int) -> Void = { _, _ in }
    /// A link was clicked.
    var onFollow: (NoteLink) -> Void = { _ in }
    var onResize: () -> Void = {}
    private(set) var isTrackingMouse = false

    static func make() -> EditorTextView {
        let storage = NSTextStorage()
        let layout = MarkdownLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layout.addTextContainer(container)

        let view = EditorTextView(frame: NSRect(x: 0, y: 0, width: 600, height: 400), textContainer: container)
        view.minSize = .zero
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = .width
        view.allowsUndo = true
        view.usesFindBar = true
        view.isIncrementalSearchingEnabled = true

        view.harden()
        return view
    }

    // MARK: Layout

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        centerColumn()
        onResize()
    }

    /// The least space round the text.
    var margin: CGFloat = 28 { didSet { centerColumn() } }

    private func centerColumn() {
        let side = ((frame.width - Theme.current.columnWidth) / 2).rounded()
        let inset = NSSize(width: max(margin, side), height: margin)
        if textContainerInset != inset { textContainerInset = inset }
    }

    func apply(_ theme: Theme) {
        backgroundColor = theme.color(.background)
        insertionPointColor = theme.color(.text)
        selectedTextAttributes = [.backgroundColor: theme.color(.selection)]
        centerColumn()
        needsDisplay = true
    }

    override func viewDidUnhide() {
        super.viewDidUnhide()
        onResize()
    }

    // MARK: Dropping files

    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { [.string, .fileURL] }

    private func files(_ info: NSDraggingInfo) -> [URL] {
        let urls = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return urls.filter { FileKind($0) != nil && FileKind($0) != .note }
    }

    private func hasFiles(_ info: NSDraggingInfo) -> Bool { info.draggingPasteboard.types?.contains(.fileURL) == true }

    override func draggingEntered(_ info: NSDraggingInfo) -> NSDragOperation {
        hasFiles(info) ? (files(info).isEmpty ? [] : .copy) : super.draggingEntered(info)
    }

    override func draggingUpdated(_ info: NSDraggingInfo) -> NSDragOperation {
        hasFiles(info) ? (files(info).isEmpty ? [] : .copy) : super.draggingUpdated(info)
    }

    override func performDragOperation(_ info: NSDraggingInfo) -> Bool {
        guard hasFiles(info) else { return super.performDragOperation(info) }
        let urls = files(info)
        guard !urls.isEmpty else { return false }
        onDropFiles(urls, characterIndexForInsertion(at: convert(info.draggingLocation, from: nil)))
        return true
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event)
        menu?.addItem(.separator())
        menu?.addItem(withTitle: "Embed File…", action: #selector(MainWindowController.embedFile(_:)), keyEquivalent: "")
        return menu
    }

    // MARK: Mouse and focus

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if toggleCheckbox(at: point) { return }
        let link = link(at: point, command: event.modifierFlags.contains(.command))
        let before = selectedRange()
        // Hold the raw view back until the button is released, so text does not
        // move under the pointer while selecting.
        isTrackingMouse = true
        super.mouseDown(with: event)
        isTrackingMouse = false
        // A drag that starts on a link selects text. Only a click follows it.
        if let link, selectedRange().length == 0 {
            setSelectedRange(before)
            onFollow(link)
        } else {
            onFocusOrMouseUp()
        }
    }

    /// The link a click at `point` should follow.
    func link(at point: NSPoint, command: Bool) -> NoteLink? {
        guard let c = character(at: point), let mark = textStorage?.attribute(.mdLink, at: c, effectiveRange: nil) as? LinkMark else { return nil }
        return mark.needsCommand && !command ? nil : mark.target
    }

    private func character(at point: NSPoint) -> Int? {
        guard let layoutManager, let textContainer, let storage = textStorage, storage.length > 0 else { return nil }
        let p = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = layoutManager.glyphIndex(for: p, in: textContainer)
        guard layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer)
            .insetBy(dx: -2, dy: -2).contains(p) else { return nil }
        let c = layoutManager.characterIndexForGlyph(at: glyph)
        return c < storage.length ? c : nil
    }

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        DispatchQueue.main.async { self.onFocusOrMouseUp() }
        return ok
    }

    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        DispatchQueue.main.async { self.onFocusOrMouseUp() }
        return ok
    }

    func toggleCheckbox(at point: NSPoint) -> Bool {
        guard let c = character(at: point), textStorage?.attribute(.mdCheckbox, at: c, effectiveRange: nil) != nil else { return false }
        let text = string as NSString
        var end = 0
        var range = NSRange(location: 0, length: 0)
        text.getLineStart(&range.location, end: nil, contentsEnd: &end, for: NSRange(location: c, length: 0))
        range.length = end - range.location
        guard let new = TaskLine.changed(text.substring(with: range), .toggle(stamp: nil)) else { return false }
        let selection = selectedRange()
        replace(range, with: new)
        let length = string.utf16.count, start = min(selection.location, length)
        setSelectedRange(NSRange(location: start, length: min(selection.length, length - start)))
        return true
    }

    // MARK: Editing

    func replace(_ range: NSRange, with text: String) {
        guard shouldChangeText(in: range, replacementString: text) else { return }
        textStorage?.replaceCharacters(in: range, with: text)
        didChangeText()
    }

    /// Return continues a list or quote. Return on an empty item ends it.
    override func insertNewline(_ sender: Any?) {
        let selection = selectedRange()
        let ns = string as NSString
        let lineRange = ns.lineRange(for: NSRange(location: selection.location, length: 0))
        let line = Array(ns.substring(with: lineRange).utf16)
        guard selection.length == 0, let shape = BlockParser.parse(line).first?.shape,
              (typingLineKind?(selection.location) ?? shape.kind) == shape.kind,
              selection.location - lineRange.location >= shape.bodyStart else { return super.insertNewline(sender) }

        let prefix = String(decoding: line[0..<shape.markerStart], as: UTF16.self)
        var marker = String(decoding: line[shape.markerStart..<shape.bodyStart], as: UTF16.self)
        switch shape.kind {
        case .bullet: break
        case .ordered, .task:
            if case .task = shape.kind { marker = marker.dropLast(4) + "[ ] " }
            let digits = marker.prefix(while: \.isNumber)
            if !digits.isEmpty { marker = "\((Int(digits) ?? 0) + 1)" + marker.dropFirst(digits.count) }
        case .paragraph, .blank:
            guard shape.quoteDepth > 0 else { return super.insertNewline(sender) }
            marker = ""
        default: return super.insertNewline(sender)
        }
        if shape.bodyStart >= shape.contentLength {
            replace(NSRange(location: lineRange.location, length: shape.contentLength), with: "")
        } else {
            insertText("\n" + prefix + marker, replacementRange: selection)
        }
    }

    /// Supplied by the editor: what the whole document says this line is.
    var typingLineKind: ((Int) -> LineKind)?

    @objc func toggleBold(_ sender: Any?) { wrap("**") }
    @objc func toggleItalic(_ sender: Any?) { wrap("*") }

    private func wrap(_ mark: String) {
        let r = selectedRange()
        let n = mark.utf16.count
        let ns = string as NSString
        let outer = NSRange(location: r.location - n, length: r.length + 2 * n)
        let inner = ns.substring(with: r)
        if outer.location >= 0, NSMaxRange(outer) <= ns.length, ns.substring(with: outer) == mark + inner + mark,
           // "*" next to another "*" belongs to bold, not italic.
           n == 2 || outer.location == 0 || ns.substring(with: NSRange(location: outer.location - 1, length: 1)) != "*" {
            replace(outer, with: inner)
            setSelectedRange(NSRange(location: outer.location, length: r.length))
        } else {
            replace(r, with: mark + inner + mark)
            setSelectedRange(NSRange(location: r.location + n, length: r.length))
        }
    }
}
