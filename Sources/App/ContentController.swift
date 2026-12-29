import AppKit

/// What tabs need from the window.
typealias TabHost = PlannerHost & DatabaseHost

/// What a tab holds: a note, a PDF, a player, a database or the planner, one at a time.
final class ContentController: NSViewController {
    let editor = EditorController()
    let pdf = PDFPaneController()
    let media = MediaPaneController()
    private(set) var planner: PlannerController?
    private(set) var database: DatabaseController?
    weak var tabHost: TabHost? { didSet { editor.databases.host = tabHost } }
    private var mediaURL: URL?
    /// From the last session, and not read until its tab is first shown.
    private var waiting: TabItem?
    /// Another tab with the same file, in another pane.
    var twin: (URL) -> ContentController? = { _ in nil }

    /// The file that is open, of any kind.
    var file: URL? { editor.note ?? pdf.url ?? mediaURL ?? database?.url ?? waiting?.file }
    /// The one that fills the tab, or those in its note.
    var databases: [DatabaseController] { database.map { [$0] } ?? editor.databases.items.map(\.database) }
    /// Nil if the tab is empty.
    var item: TabItem? { file.map(TabItem.file) ?? (planner != nil ? .planner : waiting) }

    override func loadView() {
        view = PageView(frame: NSRect(x: 0, y: 0, width: 760, height: 640))
        for child in [editor, pdf, media] as [NSViewController] { add(child) }
        show(editor)
    }

    private func add(_ child: NSViewController) {
        addChild(child)
        child.view.frame = view.bounds
        child.view.autoresizingMask = [.width, .height]
        view.addSubview(child.view)
    }

    private func show(_ visible: NSViewController) {
        for child in children { child.view.isHidden = child !== visible }
    }

    /// The current file must have been saved first. If this throws, it stays open.
    func open(_ item: TabItem) throws {
        switch item {
        case .file(let url): try open(url)
        case .planner: openPlanner()
        }
    }

    private func openPlanner() {
        guard planner == nil else { return }
        close()
        let planner = PlannerController()
        planner.host = tabHost
        self.planner = planner
        add(planner)
        show(planner)
        planner.refresh()
    }

    private func closeDatabase() {
        database?.close()
        database?.view.removeFromSuperview()
        database?.removeFromParent()
        database = nil
    }

    private func closePlanner() {
        planner?.view.removeFromSuperview()
        planner?.removeFromParent()
        planner = nil
    }

    func open(_ url: URL) throws {
        switch FileKind(url) {
        case .pdf:
            try pdf.open(url, sharing: twin(url)?.pdf.file)
            closeMedia()
            editor.close(hasFolder: true)
            show(pdf)
        case .audio, .video:
            try media.open(url)
            mediaURL = url
            pdf.close()
            editor.close(hasFolder: true)
            show(media)
        case .database:
            let new = DatabaseController(url)
            new.host = tabHost
            try new.read()
            close()
            database = new
            add(new)
            show(new)
            new.refresh()
            return
        case .note, nil:
            try editor.open(url, sharing: twin(url)?.editor.document)
            closeMedia()
            pdf.close()
            show(editor)
        }
        closePlanner()
        closeDatabase()
        waiting = nil
    }

    func openLater(_ item: TabItem) { waiting = item }

    /// Reads the waiting file, now that its tab is showing. If it can't be read, the tab is left empty.
    func wake() {
        guard let item = waiting else { return }
        do { try open(item) } catch { close() }
    }

    func close() {
        waiting = nil
        closePlanner()
        closeDatabase()
        closeMedia()
        pdf.close()
        editor.close(hasFolder: true)
        show(editor)
    }

    private func closeMedia() {
        media.close()
        mediaURL = nil
    }

    func save() -> Bool {
        for database in databases { database.finishTyping() }
        return editor.save() && pdf.save()
    }

    /// Whether it can be closed without losing anything, because another pane has it too.
    var isShared: Bool { (editor.document?.editors.filter { $0.home == nil }.count ?? 0) > 1 || (pdf.file?.panes.count ?? 0) > 1 }

    /// Shows the same place as another tab with the same file.
    func match(_ other: ContentController) {
        view.layoutSubtreeIfNeeded()
        if editor.note != nil, editor.note == other.editor.note { editor.place = other.editor.place }
        if pdf.url != nil, pdf.url == other.pdf.url { pdf.pageNumber = other.pdf.pageNumber }
        if let planner, let other = other.planner { planner.go(to: other.day, other.mode) }
    }

    func moved(to url: URL) {
        if waiting?.file != nil { waiting = .file(url) } else if editor.note != nil { editor.noteMoved(to: url) } else if pdf.url != nil { pdf.moved(to: url) } else if let database { database.url = url } else { mediaURL = url }
    }

    func diskChanged() {
        if let url = waiting?.file, Fingerprint(url) == nil { waiting = nil }
        editor.diskChanged()
        if pdf.url != nil {
            pdf.diskChanged()
            if pdf.url == nil { close() }
        }
        if let database, !database.diskChanged() { close() }
        if let mediaURL, Fingerprint(mediaURL) == nil { close() }
    }

    /// What takes the keyboard.
    var focusView: NSView? { planner != nil ? planner?.stop : database != nil ? database?.stop : editor.note != nil ? editor.textView : pdf.url != nil ? pdf.pdfView : mediaURL != nil ? media.playerView : editor.placeholder.list }

    func focus() {
        view.window?.makeFirstResponder(focusView)
    }
}

/// Behind everything in a tab. Loose pages lie over one another, so none can be seen through.
private final class PageView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
    }

    required init?(coder: NSCoder) { nil }
    @objc private func themeChanged() { needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        Theme.current.color(.background).setFill()
        bounds.fill()
    }
}
