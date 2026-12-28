import AppKit

/// Shows one note and saves it.
final class EditorController: NSViewController, NSTextViewDelegate {
    let textView = EditorTextView.make()
    private let scroll = NSScrollView()
    private let placeholder = PlaceholderView()

    /// Each note has its own undo history, so undo never reaches into another tab.
    private let undo = UndoManager()
    private let renderer: NoteRenderer
    private let completer: LinkCompleter
    var embeds: EmbedCoordinator { renderer.embeds }
    /// Set when a folder is chosen.
    var finder: FileFinder?
    /// A link to a note was clicked.
    var onFollow: (NoteLink) -> Void = { _ in }

    private(set) var note: URL?
    private var savedData = Data()
    private(set) var isDirty = false
    /// Set when a save fails or is put off, so that autosave does not keep asking.
    private var autosavePaused = false
    private var autosave: Timer?

    init() {
        // Not lazy: setting the renderer up makes the text view call back here.
        renderer = NoteRenderer(textView)
        completer = LinkCompleter(textView)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    // MARK: View

    override func loadView() {
        scroll.documentView = textView
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = true
        textView.delegate = self
        textView.setAccessibilityLabel("Note text")
        textView.onFocusOrMouseUp = { [weak self] in self?.renderer.updateActiveLines() }
        textView.onResize = { [weak self] in self?.embeds.schedule() }
        textView.onDropFiles = { [weak self] in self?.embed($0, at: $1) }
        textView.onFollow = { [weak self] in self?.onFollow($0) }
        completer.names = { [weak self] in self?.finder?.linkNames() ?? [] }
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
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

    func undoManager(for view: NSTextView) -> UndoManager? { undo }

    @objc private func scrolled() {
        embeds.schedule()
        completer.scrolled()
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

    func open(_ url: URL) throws {
        let (text, data) = try NoteIO.read(url)
        note = url
        setText(text, data)
        textView.scroll(.zero)
        placeholder.isHidden = true
        scroll.isHidden = false
    }

    func close(hasFolder: Bool) {
        note = nil
        setText("", Data())
        showPlaceholder(hasFolder: hasFolder)
    }

    /// The note was renamed or moved, but its text is the same.
    func noteMoved(to url: URL) { note = url }

    private func setText(_ text: String, _ data: Data) {
        autosave?.invalidate()
        undo.removeAllActions()
        textView.string = text
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        savedData = data
        isDirty = false
        autosavePaused = false
        completer.close()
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
        isDirty = true
        scheduleAutosave()
        renderer.textChanged()
        completer.typed()
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        renderer.selectionChanged()
        completer.caretMoved()
    }

    func textView(_ view: NSTextView, doCommandBy command: Selector) -> Bool { completer.handle(command) }

    // MARK: Embedding files

    /// Adds links to files on lines of their own, copying them into the folder if need be.
    func embed(_ files: [URL], at location: Int) {
        guard let note, let finder else { return }
        AttachmentImporter.bringIn(files, finder) { [weak self] paths, problem in
            guard let self else { return }
            if self.note == note, !paths.isEmpty { self.insert(paths.map(Embed.markdown(for:)), at: location) }
            if let problem, let window = self.view.window { NSAlert(error: problem).beginSheetModal(for: window) }
        }
    }

    private func insert(_ blocks: [String], at location: Int) {
        let text = textView.string as NSString
        let at = min(location, text.length)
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

    private func scheduleAutosave() {
        autosave?.invalidate()
        guard !autosavePaused else { return }
        autosave = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: false) { [weak self] _ in self?.save() }
    }

    /// Returns false if the text is still unsaved.
    @discardableResult
    func save() -> Bool {
        autosave?.invalidate()
        guard let note, isDirty else { return true }
        let data = Data(textView.string.utf8)
        do {
            let onDisk: Data?
            do { onDisk = try NoteIO.readData(note) } catch NoteError.missing { onDisk = nil }
            if onDisk != savedData, onDisk != data {
                switch SaveAlerts.conflict(note, missing: onDisk == nil) {
                case .alertFirstButtonReturn: break
                case .alertSecondButtonReturn:
                    if onDisk == nil { close(hasFolder: true) } else { try open(note) }
                    return true
                default:
                    autosavePaused = true
                    return false
                }
            }
            try NoteIO.write(data, to: note)
            savedData = data
            isDirty = false
            autosavePaused = false
            return true
        } catch {
            autosavePaused = true
            SaveAlerts.failed(note, error)
            return false
        }
    }

    /// Called when something in the folder changed. Unsaved text is never touched here.
    func diskChanged() {
        renderer.diskChanged()
        guard let note, !isDirty else { return }
        do {
            guard try NoteIO.readData(note, limit: NoteIO.maxBytes) != savedData else { return }
            let (text, data) = try NoteIO.read(note)
            let caret = textView.selectedRange().location
            let position = scroll.contentView.bounds.origin
            setText(text, data)
            textView.setSelectedRange(NSRange(location: min(caret, textView.string.utf16.count), length: 0))
            textView.scroll(position)
        } catch {
            close(hasFolder: true)
        }
    }
}
