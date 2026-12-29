import AppKit

/// Shows one note and saves it.
final class EditorController: NSViewController, NSTextViewDelegate {
    let textView = EditorTextView.make()
    private let scroll = NSScrollView()
    let placeholder = PlaceholderView()

    private let renderer: NoteRenderer
    private let completer: LinkCompleter
    let slash: SlashCompleter
    var embeds: EmbedCoordinator { renderer.embeds }
    var tables: TableCoordinator { renderer.tables }
    var properties: PropertiesCoordinator { renderer.properties }
    var databases: NoteDatabases { renderer.databases }
    var cites: CiteCoordinator { renderer.cites }
    /// Set when a folder is chosen.
    var finder: FileFinder?
    /// A link to a note was clicked.
    var onFollow: (NoteLink) -> Void = { _ in }

    private(set) var document: NoteDocument?
    var note: URL? { document?.url }
    var isDirty: Bool { document?.isDirty ?? false }
    /// The text is being set, not typed.
    private var isFilling = false

    init() {
        // Not lazy: setting the renderer up makes the text view call back here.
        renderer = NoteRenderer(textView)
        completer = LinkCompleter(textView)
        slash = SlashCompleter(textView)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    // MARK: View

    override func loadView() {
        scroll.documentView = textView
        scroll.useOwnScroller()
        scroll.drawsBackground = true
        textView.delegate = self
        textView.setAccessibilityLabel("Note text")
        textView.onFocusOrMouseUp = { [weak self] in self?.renderer.updateActiveLines() }
        textView.onResize = { [weak self] in
            self?.embeds.schedule()
            self?.tables.schedule()
            self?.properties.schedule()
            self?.databases.schedule()
        }
        textView.onDropFiles = { [weak self] in self?.embed($0, at: $1) }
        textView.onFollow = { [weak self] in self?.onFollow($0) }
        for completer in [completer, tables.cellCompleter] { completer.names = { [weak self] in self?.finder?.linkNames() ?? [] } }
        slash.templates = { [weak self] in self?.finder?.templates() ?? [] }
        slash.databases = { [weak self] in self?.finder?.databases() ?? [] }
        slash.onDatabase = { [weak self] in self?.insertDatabase($0) }
        slash.onTemplate = { [weak self] in self?.insertTemplate($0, at: $1) }
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        scroll.contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.frameDidChangeNotification, object: scroll.contentView)
        renderer.onEdit = { [weak self] range, delta in
            guard let self, !self.isFilling else { return }
            self.document?.edited(in: self, range, changeInLength: delta)
        }
        textView.typingLineKind = { [weak self] in self?.renderer.kind(at: $0) ?? .paragraph }
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        themeChanged()

        let root = NSView(frame: NSRect(x: 0, y: 0, width: 760, height: 640))
        for v in [scroll, placeholder] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
        }
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: root.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            placeholder.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: root.centerYAnchor),
        ])
        view = root
        showPlaceholder(hasFolder: false)
    }

    /// Each note has its own undo history, so undo never reaches into another tab.
    func undoManager(for view: NSTextView) -> UndoManager? { document?.undo }

    @objc private func scrolled() {
        embeds.schedule()
        tables.schedule()
        databases.schedule()
        cites.box.close()
        completer.scrolled()
        slash.scrolled()
        tables.cellCompleter.scrolled()
    }

    @objc private func themeChanged() {
        let theme = Theme.current
        scroll.backgroundColor = theme.color(.background)
        textView.apply(theme)
        placeholder.apply(theme)
        renderer.themeChanged()
    }

    func showPlaceholder(hasFolder: Bool) {
        placeholder.show(hasFolder: hasFolder)
        placeholder.isHidden = false
        scroll.isHidden = true
    }

    // MARK: Opening and closing

    /// If the note is open in another pane, `shared` is what that pane has.
    func open(_ url: URL, sharing shared: NoteDocument? = nil) throws {
        let text: String, next: NoteDocument
        if let shared {
            (text, next) = (shared.text, shared)
        } else {
            let read = try NoteIO.read(url)
            (text, next) = (read.0, NoteDocument(url, read.1))
        }
        document?.remove(self)
        document = next
        next.add(self)
        setText(text)
        textView.scroll(.zero)
        placeholder.isHidden = true
        scroll.isHidden = false
    }

    func close(hasFolder: Bool) {
        document?.remove(self)
        document = nil
        setText("")
        showPlaceholder(hasFolder: hasFolder)
    }

    /// The note was renamed or moved, but its text is the same.
    func noteMoved(to url: URL) { document?.moved(to: url) }

    /// The note was changed by another app.
    func reload(_ text: String) {
        let caret = textView.selectedRange().location, position = scroll.contentView.bounds.origin
        setText(text)
        textView.setSelectedRange(NSRange(location: min(caret, textView.string.utf16.count), length: 0))
        textView.scroll(position)
    }

    private func setText(_ text: String) {
        isFilling = true
        textView.string = text
        isFilling = false
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        completer.close()
        slash.close()
        renderer.load(note: note, finder: finder)
    }

    /// Puts the caret at a heading and scrolls it to the top. Does nothing if there is none.
    func show(heading: String) {
        if let location = renderer.location(ofHeading: heading) { show(location) }
    }

    /// The same for a line, counted from 0.
    func show(line: Int) {
        if let location = renderer.location(ofLine: line) { show(location) }
    }

    private func show(_ location: Int) {
        guard let layout = textView.layoutManager else { return }
        textView.setSelectedRange(NSRange(location: location, length: 0))
        // Lay out as far as the screen after the heading, so that its place is known and can be reached.
        let end = min(location + 5_000, textView.string.utf16.count)
        layout.ensureLayout(forCharacterRange: NSRange(location: 0, length: end))
        textView.sizeToFit()
        let line = layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: location), effectiveRange: nil)
        textView.scroll(NSPoint(x: 0, y: max(0, line.minY + textView.textContainerOrigin.y - 12)))
    }

    /// Moves a section or changes its level. Returns the line its heading is on afterwards.
    func changeOutline(_ change: Outline.Change, line: Int) -> Int? {
        guard let edit = Outline(Array(textView.string.utf16)).edit(change, line: line) else { return nil }
        textView.breakUndoCoalescing()
        textView.replace(edit.range, with: edit.text)
        show(line: edit.line)
        return edit.line
    }

    /// Updates links after a file they lead to has moved. Returns how many could not be updated.
    func updateLinks(_ rewriter: LinkRewriter, path: String) -> Int {
        let (edits, failed) = rewriter.edits(for: Array(textView.string.utf16), note: path)
        apply(edits)
        return failed
    }

    /// Makes changes that did not come from typing.
    func apply(_ edits: [TextEdit]) {
        textView.breakUndoCoalescing()
        let selection = textView.selectedRange()
        for edit in edits.reversed() { textView.replace(edit.range, with: edit.text) }
        // Keep the caret where it was in the text around it.
        let shift = edits.filter { NSMaxRange($0.range) <= selection.location }.reduce(0) { $0 + $1.text.utf16.count - $1.range.length }
        if !edits.isEmpty { textView.setSelectedRange(NSRange(location: selection.location + shift, length: 0)) }
    }

    // MARK: Typing

    func textDidChange(_ notification: Notification) {
        document?.changed(in: self)
        renderer.textChanged()
        completer.typed()
        slash.textChanged()
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        renderer.selectionChanged()
        completer.caretMoved()
        slash.caretMoved()
    }

    func textView(_ view: NSTextView, shouldChangeTextIn range: NSRange, replacementString text: String?) -> Bool { text.map { tables.allows(range, $0) && properties.allows(range, $0) && databases.allows(range, $0) } ?? true }

    func textView(_ view: NSTextView, willChangeSelectionFromCharacterRange old: NSRange, toCharacterRange new: NSRange) -> NSRange { databases.kept(properties.kept(tables.snapped(new, from: old), from: old), from: old) }

    func textView(_ view: NSTextView, doCommandBy command: Selector) -> Bool { completer.handle(command) || slash.handle(command) }

    // MARK: Embedding files

    /// Adds links to files on lines of their own, copying them into the folder if need be.
    func embed(_ files: [URL], at location: Int) {
        guard let note, let finder else { return }
        AttachmentImporter.bringIn(files, finder) { [weak self] paths, problem in
            guard let self else { return }
            if self.note == note, !paths.isEmpty { self.insert(paths.map(Embed.markdown(for:)), at: location) }
            if let problem { Dialog.tell(problem.localizedDescription, over: self.view.window) }
        }
    }

    private func insert(_ blocks: [String], at location: Int) {
        let text = textView.string as NSString
        let at = min(databases.outside(tables.outside(location)), text.length)
        let line = text.lineRange(for: NSRange(location: at, length: 0))
        let before = text.substring(with: NSRange(location: line.location, length: at - line.location))
        let after = text.substring(with: NSRange(location: at, length: NSMaxRange(line) - at))
        let blank = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let new = (blank(before) ? "" : "\n") + blocks.joined(separator: "\n") + (after.hasPrefix("\n") ? "" : "\n")
        textView.replace(NSRange(location: at, length: 0), with: new)
        textView.setSelectedRange(NSRange(location: min(at + new.utf16.count + (after.hasPrefix("\n") ? 1 : 0), textView.string.utf16.count), length: 0))
        // Files just copied in were not there when their lines were last measured.
        renderer.diskChanged()
    }

    // MARK: Saving

    @discardableResult
    func save() -> Bool { document?.save() ?? true }

    func diskChanged() {
        renderer.diskChanged()
        document?.diskChanged()
    }

    // MARK: The same note in another pane

    /// Makes a change that was made in another pane. Its undo is kept there.
    func mirror(_ range: NSRange, _ text: String, isUndo: Bool) {
        isFilling = true
        defer { isFilling = false }
        textView.breakUndoCoalescing()
        let old = textView.selectedRange(), delta = text.utf16.count - range.length
        /// Stays beside the same text. In the middle of what was replaced, it goes to the end of it.
        func moved(_ place: Int) -> Int { place <= range.location ? place : place >= NSMaxRange(range) ? place + delta : range.location + text.utf16.count }
        textView.textStorage?.replaceCharacters(in: range, with: text)
        let start = moved(old.location), end = moved(NSMaxRange(old))
        let hasKeyboard = textView.window?.firstResponder === textView
        textView.setSelectedRange(isUndo && hasKeyboard ? NSRange(location: range.location + text.utf16.count, length: 0) : NSRange(location: start, length: end - start))
        renderer.textChanged()
        completer.close()
        slash.close()
        if isUndo, hasKeyboard { textView.scrollRangeToVisible(textView.selectedRange()) }
    }

    /// The caret and how far down the note is scrolled, to show it the same way in a new pane.
    var place: (selection: NSRange, top: NSPoint) {
        get { (textView.selectedRange(), scroll.contentView.bounds.origin) }
        set {
            textView.setSelectedRange(newValue.selection)
            textView.layoutManager?.ensureLayout(for: textView.textContainer!)
            textView.scroll(newValue.top)
        }
    }
}
