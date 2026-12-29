import AppKit

/// A strip below a note where its footnotes are written. It shows the same note, so the sentence stays where it is.
final class FootnoteStrip: NSView {
    private static let header: CGFloat = 28, key = "footnoteStripHeight"
    let editor = EditorController()
    private unowned let main: EditorController
    private let close: PlannerButton
    private var from: CGFloat?
    /// The room the note leaves for it at the bottom.
    var onHeight: (CGFloat) -> Void = { _ in }
    var isOpen: Bool { !isHidden }

    private var height: CGFloat {
        let saved = Session.defaults.double(forKey: Self.key), room = superview?.bounds.height ?? 640
        return min(max(saved == 0 ? room * 0.28 : saved, 90), max(90, room - 120))
    }

    init(_ main: EditorController) {
        self.main = main
        weak var strip: FootnoteStrip?
        close = PlannerButton("close-footnotes", "", symbol: "xmark", .bare, tip: "Close the footnotes") { strip?.leave() }
        super.init(frame: .zero)
        strip = self
        editor.home = main
        editor.textView.margin = 12
        editor.textView.setAccessibilityLabel("Footnotes")
        for view in [editor.view, close] { addSubview(view) }
        isHidden = true
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    @objc private func themeChanged() { needsDisplay = true }

    // MARK: Opening and closing

    /// Shows a place in the note, with the caret there.
    func open(at place: Int) throws {
        guard let note = main.note, let document = main.document else { return }
        editor.finder = main.finder
        editor.onFollow = main.onFollow
        editor.embeds.onOpen = main.embeds.onOpen
        editor.databases.host = main.databases.host
        if editor.document !== document { try editor.open(note, sharing: document) }
        isHidden = false
        fit()
        layoutSubtreeIfNeeded()
        editor.select(place)
        showLine()
    }

    /// Puts the line with the caret near the top, with those after it below.
    private func showLine() {
        let view = editor.textView
        guard let layout = view.layoutManager, let container = view.textContainer else { return }
        layout.ensureLayout(for: container)
        view.sizeToFit()
        let caret = view.selectedRange().location, length = view.string.utf16.count
        guard length > 0 else { return }
        let line = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: min(caret, length - 1)), effectiveRange: nil)
        view.scroll(NSPoint(x: 0, y: max(0, min(line.minY, view.frame.height - (view.enclosingScrollView?.contentSize.height ?? 0)))))
    }

    /// Closes it, and goes back to the note if the keyboard was here.
    func leave() {
        let hadKeyboard = (window?.firstResponder as? NSView)?.isDescendant(of: self) == true
        isHidden = true
        onHeight(0)
        if hadKeyboard { main.textView.window?.makeFirstResponder(main.textView) }
        // Undo works through the text it was typed in, so that is kept until the note closes.
        if main.document?.wasChanged(in: editor) != true { editor.close(hasFolder: true) }
    }

    /// The note is closing, or another is taking its place.
    func forget() {
        isHidden = true
        onHeight(0)
        if editor.note != nil { editor.close(hasFolder: true) }
    }

    // MARK: Its size

    func fit() {
        guard isOpen, let superview else { return }
        let height = height
        frame = NSRect(x: 0, y: superview.isFlipped ? superview.bounds.height - height : 0, width: superview.bounds.width, height: height)
        onHeight(height)
    }

    override func setFrameSize(_ size: NSSize) {
        super.setFrameSize(size)
        editor.view.frame = NSRect(x: 0, y: Self.header, width: size.width, height: max(0, size.height - Self.header))
        close.frame = NSRect(x: size.width - 34, y: 2, width: 26, height: 24)
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) { from = convert(event.locationInWindow, from: nil).y }
    override func mouseUp(with event: NSEvent) { from = nil }

    override func mouseDragged(with event: NSEvent) {
        guard let from, let superview else { return }
        let place = superview.convert(event.locationInWindow, from: nil).y
        Session.defaults.set(Double(max(90, (superview.isFlipped ? superview.bounds.height - place : place) + from)), forKey: Self.key)
        fit()
    }

    override func draw(_ dirtyRect: NSRect) {
        let bar = NSRect(x: 0, y: 0, width: bounds.width, height: Self.header)
        theme.color(.background).setFill()
        bounds.fill()
        theme.color(.line).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
        theme.color(.hairline).setFill()
        NSRect(x: 0, y: bar.maxY - 1, width: bounds.width, height: 1).fill()
        let words = PlannerLook.text("Footnotes", PlannerLook.font(12, .semibold), theme.color(.secondary))
        words.draw(at: NSPoint(x: 14, y: ((bar.height - words.size().height) / 2).rounded()))
    }
}

extension FootnoteStrip: PointerView {
    func pointer(at point: NSPoint, command: Bool) -> NSCursor? { point.y < Self.header ? .resizeUpDown : nil }
}
