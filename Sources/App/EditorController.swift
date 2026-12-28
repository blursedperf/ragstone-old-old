import AppKit

/// Shows one note, keeps its styling up to date and saves it.
final class EditorController: NSViewController, NSTextViewDelegate, NSTextStorageDelegate {
    let textView = EditorTextView.make()
    private let scroll = NSScrollView()
    private let placeholder = NSStackView()
    private let placeholderTitle = NSTextField(labelWithString: "")
    private let placeholderDetail = NSTextField(wrappingLabelWithString: "")
    private let chooseButton = NSButton(title: "Choose Folder…", target: nil, action: #selector(MainWindowController.chooseFolder(_:)))

    private let styler = Styler()
    lazy var embeds = EmbedCoordinator(textView)
    /// Set when a folder is chosen.
    var resolver: EmbedResolver?
    private var units: [UInt16] = []
    private var lines: [Line] = []
    private var active: Set<Int> = []
    /// The range typed in since the last restyle.
    private var pendingEdit: NSRange?

    private(set) var note: URL?
    private var savedData = Data()
    private(set) var isDirty = false
    /// Set when a save fails or is put off, so that autosave does not keep asking.
    private var autosavePaused = false
    private var autosave: Timer?

    // MARK: View

    override func loadView() {
        scroll.documentView = textView
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = true
        scroll.backgroundColor = .textBackgroundColor
        textView.backgroundColor = .textBackgroundColor
        textView.delegate = self
        textView.textStorage?.delegate = self
        textView.setAccessibilityLabel("Note text")
        textView.onFocusOrMouseUp = { [weak self] in self?.updateActiveLines() }
        textView.onResize = { [weak self] in self?.embeds.schedule() }
        textView.onDropFiles = { [weak self] in self?.embed($0, at: $1) }
        styler.embedHeight = { [weak self] in self?.embeds.height($0) ?? 0 }
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        textView.typingLineKind = { [weak self] location in
            guard let self, !self.lines.isEmpty else { return .paragraph }
            return self.lines[LineDiff.index(of: location, in: self.lines)].shape.kind
        }

        placeholderTitle.font = .systemFont(ofSize: 20, weight: .semibold)
        placeholderDetail.textColor = .secondaryLabelColor
        placeholderDetail.alignment = .center
        placeholderDetail.preferredMaxLayoutWidth = 340
        chooseButton.bezelStyle = .rounded
        chooseButton.controlSize = .large
        chooseButton.keyEquivalent = "\r"
        placeholder.orientation = .vertical
        placeholder.spacing = 10
        placeholder.setViews([placeholderTitle, placeholderDetail, chooseButton], in: .center)
        placeholder.setCustomSpacing(18, after: placeholderDetail)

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

    @objc private func scrolled() { embeds.schedule() }

    func showPlaceholder(hasFolder: Bool) {
        placeholderTitle.stringValue = hasFolder ? "Nothing open" : "Choose a folder to work on"
        placeholderDetail.stringValue = hasFolder
            ? "Select a file in the sidebar, or press ⌘N to make a note."
            : "Cloister can read and change only the folder you choose. It has no network access."
        chooseButton.isHidden = hasFolder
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
        textView.undoManager?.removeAllActions()
        textView.string = text
        textView.typingAttributes = styler.baseAttributes
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        savedData = data
        isDirty = false
        autosavePaused = false
        pendingEdit = nil
        active = []
        embeds.reset(note: note, resolver: resolver)
        units = Self.units(of: textView.string)
        lines = BlockParser.parse(units)
        embeds.update(lines, units)
        restyle(Array(lines.indices))
        updateActiveLines()
    }

    private static func units(of string: String) -> [UInt16] {
        let ns = string as NSString
        return Array(unsafeUninitializedCapacity: ns.length) { buffer, count in
            if let base = buffer.baseAddress { ns.getCharacters(base, range: NSRange(location: 0, length: ns.length)) }
            count = ns.length
        }
    }

    // MARK: Live rendering

    func textStorage(_ storage: NSTextStorage, didProcessEditing mask: NSTextStorageEditActions,
                     range: NSRange, changeInLength delta: Int) {
        guard mask.contains(.editedCharacters) else { return }
        if let p = pendingEdit {
            let lo = min(p.location, range.location)
            let hi = min(max(NSMaxRange(p) + delta, NSMaxRange(range)), storage.length)
            pendingEdit = NSRange(location: lo, length: max(0, hi - lo))
        } else {
            pendingEdit = range
        }
    }

    func textDidChange(_ notification: Notification) {
        isDirty = true
        scheduleAutosave()
        // Restyling would break text that an input method is still composing.
        guard !textView.hasMarkedText() else { return }

        let old = lines
        units = Self.units(of: textView.string)
        lines = BlockParser.parse(units)
        embeds.update(lines, units)
        let (prefix, suffix) = LineDiff.common(old, lines)
        var dirty = Set(prefix..<(lines.count - suffix))
        if let edit = pendingEdit {
            dirty.formUnion(LineDiff.index(of: edit.location, in: lines)...LineDiff.index(of: NSMaxRange(edit), in: lines))
        }
        pendingEdit = nil

        let shift = lines.count - old.count
        let before = Set(active.compactMap { i -> Int? in
            if i < prefix { return i }
            return i >= old.count - suffix ? i + shift : nil
        })
        active = linesAtSelection()
        restyle(Array(dirty.union(before.symmetricDifference(active))))
        textView.typingAttributes = styler.baseAttributes
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        if !textView.isTrackingMouse { updateActiveLines() }
        textView.typingAttributes = styler.baseAttributes
    }

    private func updateActiveLines() {
        // While an edit is pending, `lines` is out of date. textDidChange follows.
        guard pendingEdit == nil, !textView.hasMarkedText() else { return }
        let now = linesAtSelection()
        guard now != active else { return }
        let changed = now.symmetricDifference(active)
        active = now
        restyle(Array(changed))
    }

    /// The lines shown as raw Markdown: those holding either end of the selection.
    private func linesAtSelection() -> Set<Int> {
        guard !lines.isEmpty, textView.window?.firstResponder === textView else { return [] }
        let r = textView.selectedRange()
        return [LineDiff.index(of: r.location, in: lines), LineDiff.index(of: NSMaxRange(r), in: lines)]
    }

    private func restyle(_ indexes: [Int]) {
        guard let storage = textView.textStorage, !indexes.isEmpty else { return }
        storage.beginEditing()
        for i in indexes { styler.apply(lines[i], text: units, active: active.contains(i), to: storage) }
        storage.endEditing()
        embeds.schedule()
    }

    // MARK: Embedding files

    /// Adds links to files on lines of their own. Files from elsewhere are first
    /// copied into the Attachments folder, off the main thread as they can be large.
    func embed(_ files: [URL], at location: Int) {
        guard let note, let resolver else { return }
        let folder = resolver.root.appendingPathComponent("Attachments", isDirectory: true)
        DispatchQueue.global(qos: .userInitiated).async {
            var paths: [String] = []
            var problem: Error?
            for file in files {
                do {
                    if let path = resolver.relativePath(file) { paths.append(path); continue }
                    var info = stat()
                    guard lstat(file.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { throw NoteError.notRegularFile }
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    let copy = NoteIO.freeURL(in: folder, base: file.deletingPathExtension().lastPathComponent, ext: file.pathExtension)
                    try FileManager.default.copyItem(at: file, to: copy)
                    guard let path = resolver.relativePath(copy) else { throw NoteError.missing }
                    paths.append(path)
                } catch { problem = error }
            }
            DispatchQueue.main.async {
                if self.note == note, !paths.isEmpty { self.insert(paths.map(Embed.markdown(for:)), at: location) }
                if let problem, let window = self.view.window { NSAlert(error: problem).beginSheetModal(for: window) }
            }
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
        restyle(embeds.diskChanged())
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
        if !textView.hasMarkedText() { restyle(embeds.diskChanged()) }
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
