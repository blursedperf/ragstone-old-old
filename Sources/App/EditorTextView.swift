import AppKit

/// A plain-text view with every system feature that could pass note text to
/// another process, device or service switched off.
final class EditorTextView: NSTextView {
    static let columnWidth: CGFloat = 720

    var onFocusOrMouseUp: () -> Void = {}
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

        view.isRichText = false
        view.importsGraphics = false
        view.isAutomaticLinkDetectionEnabled = false
        view.isAutomaticDataDetectionEnabled = false
        view.isAutomaticTextCompletionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.smartInsertDeleteEnabled = false
        view.inlinePredictionType = .no
        view.writingToolsBehavior = .none
        return view
    }

    // MARK: Layout

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        let inset = NSSize(width: max(28, ((size.width - Self.columnWidth) / 2).rounded()), height: 28)
        if textContainerInset != inset { textContainerInset = inset }
    }

    // MARK: Nothing leaves

    /// Offers nothing to the Services menu.
    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?,
                                 returnType: NSPasteboard.PasteboardType?) -> Any? { nil }

    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [.string] }
    override var acceptableDragTypes: [NSPasteboard.PasteboardType] { [.string] }

    /// Copies for this Mac only, so Universal Clipboard does not send it to other devices.
    override func copy(_ sender: Any?) {
        let range = selectedRange()
        guard range.length > 0 else { return }
        let board = NSPasteboard.general
        board.prepareForNewContents(with: .currentHostOnly)
        board.setString((string as NSString).substring(with: range), forType: .string)
    }

    override func cut(_ sender: Any?) {
        guard selectedRange().length > 0 else { return }
        copy(sender)
        delete(sender)
    }

    /// Replaces the standard menu, which has Look Up, Translate, Search and Share.
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        menu.allowsContextMenuPlugIns = false
        menu.addItem(withTitle: "Cut", action: #selector(cut(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Copy", action: #selector(copy(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Paste", action: #selector(paste(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Select All", action: #selector(selectAll(_:)), keyEquivalent: "")
        return menu
    }

    /// Force-click and three-finger tap look a word up, which can go online.
    override func quickLook(with event: NSEvent) {}

    // MARK: Mouse and focus

    override func mouseDown(with event: NSEvent) {
        if toggleCheckbox(at: convert(event.locationInWindow, from: nil)) { return }
        // Hold the raw view back until the button is released, so text does not
        // move under the pointer while selecting.
        isTrackingMouse = true
        super.mouseDown(with: event)
        isTrackingMouse = false
        onFocusOrMouseUp()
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
        guard let layoutManager, let textContainer, let storage = textStorage, storage.length > 0 else { return false }
        let p = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = layoutManager.glyphIndex(for: p, in: textContainer)
        guard layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer)
            .insetBy(dx: -2, dy: -2).contains(p) else { return false }
        let c = layoutManager.characterIndexForGlyph(at: glyph)
        guard c < storage.length, storage.attribute(.mdCheckbox, at: c, effectiveRange: nil) != nil else { return false }
        let range = NSRange(location: c, length: 1)
        let selection = selectedRange()
        replace(range, with: (string as NSString).substring(with: range) == " " ? "x" : " ")
        setSelectedRange(selection)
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
        case .task: marker = String(marker.prefix(1)) + " [ ] "
        case .ordered:
            let digits = marker.prefix(while: \.isNumber)
            marker = "\((Int(digits) ?? 0) + 1)" + marker.dropFirst(digits.count)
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
