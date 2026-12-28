import UIKit

/// An open note: its text, and saving it.
final class NotePage: Page, UITextViewDelegate {
    let text = NoteView()
    private(set) lazy var painter = NotePainter(text)
    private(set) lazy var tools = KeyTools(text)
    private let file: NoteFile
    private let wait = UILabel()
    private(set) var isLoaded = false
    private var onLoad: [() -> Void] = []

    /// Goes up with every change, to tell whether more was typed while a save was under way.
    private var revision = 0
    private var savedRevision = 0
    private var autosave: Timer?
    private var isFailing = false
    var isDirty: Bool { revision != savedRevision }

    /// What is in the notes folder.
    var finder: FileFinder? { didSet { painter.finder = finder; readKinds() } }
    var onFollow: (NoteLink) -> Void = { _ in }
    var onOpen: (Embed) -> Void = { _ in }
    var onSave: () -> Void = {}
    /// The note can't be read any more.
    var onGone: (Error) -> Void = { _ in }

    override init(_ url: URL) {
        file = NoteFile(url)
        super.init(url)
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        text.fill(view)
        text.delegate = self
        text.inputAccessoryView = tools
        text.onChange = { [weak self] in self?.changed() }
        text.onFollow = { [weak self] in self?.onFollow($0) }
        text.onOpen = { [weak self] in self?.onOpen($0) }
        text.embedAt = { [weak self] in self?.painter.embed(at: $0) }
        text.isEditable = false
        painter.note = url
        setUpProperties()
        view.add(wait)
        NSLayoutConstraint.activate([wait.centerXAnchor.constraint(equalTo: view.centerXAnchor), wait.centerYAnchor.constraint(equalTo: view.centerYAnchor)])
        themeChanged()
        file.read { [weak self] in self?.opened($0) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in if self?.isLoaded == false { self?.wait.text = "Getting this note from iCloud…" } }
    }

    private func opened(_ result: Result<String, Error>) {
        wait.isHidden = true
        switch result {
        case .success(let new):
            text.text = new
            text.undoManager?.removeAllActions()
            painter.load()
            text.selectedRange = NSRange(location: 0, length: 0)
            text.isEditable = true
            isLoaded = true
            onLoad.forEach { $0() }
            onLoad = []
        case .failure(let error): onGone(error)
        }
    }

    func whenLoaded(_ work: @escaping () -> Void) {
        loadViewIfNeeded()
        if isLoaded { work() } else { onLoad.append(work) }
    }

    override func moved(to url: URL) {
        super.moved(to: url)
        painter.note = url
    }

    /// Call on the files' queue, just after the file has moved.
    func fileMoved(to url: URL) { file.moved(to: url) }

    override func themeChanged() {
        super.themeChanged()
        text.apply(Theme.current)
        painter.themeChanged()
        tools.colour()
        (wait.font, wait.textColor) = (Look.font(15), Theme.current.color(.secondary))
    }

    // MARK: Typing

    func textView(_ view: UITextView, shouldChangeTextIn range: NSRange, replacementText new: String) -> Bool {
        guard properties.allows(range, new) else { return false }
        guard new == "\n", range.length == 0 else { return true }
        let (line, typed) = text.caretLine
        switch LineTools.newline(in: Array(typed.utf16), at: range.location - line.location, kind: painter.kind(at: range.location)) {
        case nil: return true
        case .endList(let length): text.replace(NSRange(location: line.location, length: length), with: "")
        case .goOn(let start):
            text.replace(range, with: "\n" + start)
            text.selectedRange = NSRange(location: range.location + 1 + start.utf16.count, length: 0)
            text.scrollRangeToVisible(text.selectedRange)
        }
        return false
    }

    func textViewDidChange(_ view: UITextView) { changed() }

    func textViewDidChangeSelection(_ view: UITextView) {
        guard isLoaded else { return }
        properties.selectionChanged()
        painter.caretMoved()
        tools.update()
    }

    func textViewDidBeginEditing(_ view: UITextView) { properties.selectionChanged(); painter.caretMoved(); tools.update() }

    func textViewDidEndEditing(_ view: UITextView) {
        properties.stoppedTyping()
        painter.caretMoved()
        save()
    }

    /// Only the plain editing commands, and bold and italic.
    func textView(_ view: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
        let standard = suggestedActions.filter { ($0 as? UIMenu)?.identifier == .standardEdit }
        guard range.length > 0 else { return UIMenu(children: standard) }
        return UIMenu(children: standard + [
            UIAction(title: "Bold", image: UIImage(systemName: "bold")) { [weak text] _ in text?.wrap("**") },
            UIAction(title: "Italic", image: UIImage(systemName: "italic")) { [weak text] _ in text?.wrap("*") },
        ])
    }

    private func changed() {
        // Both the text view and what changed it may say so.
        guard isLoaded, painter.hasEdit else { return }
        painter.textChanged()
        tools.update()
        revision += 1
        autosave?.invalidate()
        guard !isFailing else { return }
        autosave = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: false) { [weak self] _ in self?.save() }
    }

    // MARK: Saving

    override func save() {
        autosave?.invalidate()
        guard isLoaded, isDirty else { return }
        let writing = revision
        file.write(text.text) { [weak self] outcome in self?.wrote(writing, outcome) }
    }

    private func wrote(_ writing: Int, _ outcome: NoteFile.Outcome) {
        switch outcome {
        case .saved:
            (savedRevision, isFailing) = (writing, false)
            onSave()
        case .conflict(let copy, let onDisk):
            // What was typed since the save began belongs in the copy too.
            if revision != writing { NoteFile(copy).overwrite(text.text) }
            reload(onDisk)
            tell("This note was also changed somewhere else", "It now shows that version. What you wrote is beside it, in “\(copy.deletingPathExtension().lastPathComponent)”.")
            onSave()
        case .failed(let error):
            if !isFailing { tell("“\(url.lastPathComponent)” could not be saved", error.localizedDescription + " What you wrote is still here, and Ragstone will try again when you leave the note.") }
            isFailing = true
        }
    }

    private func reload(_ new: String) {
        let place = text.contentOffset, caret = text.selectedRange.location
        text.text = new
        text.undoManager?.removeAllActions()
        painter.load()
        text.selectedRange = NSRange(location: min(caret, new.utf16.count), length: 0)
        text.setContentOffset(place, animated: false)
        savedRevision = revision
    }

    /// Unsaved text is never touched here.
    override func diskChanged() {
        guard isLoaded else { return }
        readKinds()
        painter.diskChanged()
        guard !isDirty else { return }
        file.readIfChanged { [weak self] result in
            guard let self, !self.isDirty, let result else { return }
            switch result {
            case .success(let new): if new != self.text.text { self.reload(new) }
            case .failure(let error): self.onGone(error)
            }
        }
    }

    // MARK: Going to a place

    func show(line: Int, caretAtEnd: Bool = false) {
        whenLoaded { [weak self] in
            guard let self, let start = self.painter.location(ofLine: line) else { return }
            self.text.selectedRange = NSRange(location: start, length: 0)
            if caretAtEnd { self.text.selectedRange = NSRange(location: NSMaxRange(self.text.caretLine.range), length: 0) }
            self.scroll(to: start)
        }
    }

    func show(heading: String) {
        whenLoaded { [weak self] in
            guard let self, let start = self.painter.location(ofHeading: heading) else { return }
            self.scroll(to: start)
        }
    }

    /// Puts a place near the top.
    private func scroll(to place: Int) {
        view.layoutIfNeeded()
        let layout = text.layoutManager
        layout.ensureLayout(forCharacterRange: NSRange(location: 0, length: min(place + 2_000, text.textStorage.length)))
        let glyph = layout.glyphIndexForCharacter(at: place)
        guard glyph < layout.numberOfGlyphs else { return }
        let y = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY
        text.layoutIfNeeded()
        text.setContentOffset(CGPoint(x: 0, y: min(max(0, y - 24), max(0, text.contentSize.height - text.bounds.height))), animated: false)
    }
}
