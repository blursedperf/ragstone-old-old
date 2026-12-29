import AppKit

final class MainWindowController: NSWindowController, NSWindowDelegate, NSMenuItemValidation {
    let panes = PanesController()
    /// The pane in use.
    var tabs: TabsController { panes.current }
    /// What its chosen tab holds.
    var content: ContentController { tabs.current }
    var editor: EditorController { content.editor }
    let drawbridge = DrawbridgeController()
    let usage = Usage(Session.defaults)
    let pins = Pins(Session.defaults)
    private(set) var layout: WindowLayout!
    private var folder: URL?
    private var watcher: FolderWatcher?
    private var setAside: SetAsideWatch?
    let linkUpdater = LinkUpdater()
    private let plannerEditor = PrivateTextView.forFields()
    /// What the notes hold: their text, headings, tags, properties, links and tasks.
    private(set) var indexer: Indexer?
    /// The notes as databases see them, until something changes.
    var rows = DatabaseRows()

    init() {
        let window = PointerWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 720),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        super.init(window: window)
        layout = WindowLayout(panes: panes, dock: drawbridge.dock)
        window.contentViewController = layout
        window.setContentSize(NSSize(width: 1080, height: 720))
        window.title = "Ragstone"
        // Keeps window contents out of the system's saved application state.
        window.isRestorable = false
        window.acceptsMouseMovedEvents = true
        window.delegate = self
        // The top bar takes the title bar's place, behind the window's buttons.
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.minSize = NSSize(width: 480, height: 320)
        window.center()
        window.setFrameAutosaveName("Main")
        panes.follow(window)
        panes.onChange = { [weak self] in self?.syncNote() }
        // The note stays open beside the file it embeds.
        panes.onOpenEmbed = { [weak self] url in
            guard let self, self.open(url) else { return }
            self.content.focus()
        }
        panes.tabHost = self
        setUpDrawbridge()
        setUpBars()
        PlannerSettings.apply()
        panes.onFollow = { [weak self] in self?.follow($0) }
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(shortcutsChanged), name: ShortcutStore.changed, object: nil)
        themeChanged()
    }

    required init?(coder: NSCoder) { nil }

    /// What shows for a moment while the window changes size. Everything else listens for itself.
    @objc private func themeChanged() { window?.backgroundColor = Theme.current.color(.chrome) }

    // MARK: Folder

    func reopenLastFolder() {
        if let url = FolderAccess.reopen() { use(url, restoringTabs: true); openAtLaunch() }
    }

    func use(_ url: URL, restoringTabs: Bool = false) {
        let finder = FileFinder(root: url)
        // Read this first, because resetting the tabs records that none are open.
        let session = restoringTabs ? Session.load(finder) : nil
        if let old = folder, old != url { old.stopAccessingSecurityScopedResource() }
        folder = url
        panes.reset(finder)
        let indexer = Indexer(root: url)
        self.indexer = indexer
        rows = DatabaseRows()
        finder.properties = { [weak indexer] in indexer?.index.notes.values.map(\.facts.properties) ?? [] }
        finder.templates = { [weak indexer] in Self.templates(indexer?.index.notes.keys.map { $0 } ?? []) }
        finder.read = { [weak self] in self?.text(of: $0) }
        FolderSettings.use(folder: url.path)
        usage.use(folder: url.path)
        pins.use(folder: url.path)
        indexer.onChange = { [weak self] in
            self?.drawbridge.refresh()
            self?.updateBottomBar()
            self?.refreshPlanners()
            self?.refreshDatabases()
            self?.lookForSetAside()
        }
        indexer.refresh()
        let setAside = SetAsideWatch(root: url)
        self.setAside = setAside
        setAside.onFind = { [weak self] found in
            let (title, text) = SetAsideWatch.words(found)
            Dialog.tell(title, text, over: self?.window)
            indexer.refresh()
        }
        watcher = FolderWatcher(url) { [weak self] in
            indexer.refresh()
            self?.lookForSetAside()
            self?.drawbridge.refresh()
            // Look for the files again first, so that links and embeds see what is there now.
            finder.refresh { self?.panes.diskChanged() }
        }
        if let session {
            panes.restore(session)
            content.focus()
        }
    }

    private func lookForSetAside() { setAside?.look(at: indexer.map { Array($0.index.notes.keys) } ?? []) }

    /// Matches the title, the Drawbridge and the bottom bar to the chosen tab.
    private func syncNote() {
        let note = content.file
        leaveNote()
        window?.title = note.map(Self.title) ?? (content.planner != nil ? "Planner" : nil) ?? folder?.lastPathComponent ?? "Ragstone"
        drawbridge.refresh()
        updateBottomBar()
        if let folder { panes.session.save(for: folder) }
    }

    private static func title(_ url: URL) -> String { FileNode(url: url, isFolder: false).title }

    /// The note that was last in use.
    var lastNote: URL?

    // MARK: Files

    func open(_ url: URL) -> Bool {
        do {
            try panes.open(.file(url))
            if let folder { usage.record(.note, String(url.path.dropFirst(folder.path.count + 1))) }
            return true
        } catch {
            Dialog.tell("“\(url.lastPathComponent)” could not be opened", error.localizedDescription, over: window)
            return false
        }
    }

    /// Follows a file or folder to its new place.
    func moved(_ old: URL, to new: URL) {
        panes.moved(old, to: new)
        if let folder {
            let path = { (url: URL) in String(url.path.dropFirst(folder.path.count + 1)) }
            let move = Move(old: path(old), new: path(new))
            usage.apply(move)
            pins.apply(move)
            FolderSettings.apply(move)
        }
        updateLinks(from: old, to: new)
    }

    // MARK: Commands

    @objc func saveNote(_ sender: Any?) { _ = content.save() }
    @objc func focusEditor(_ sender: Any?) { content.focus() }

    @objc func newTab(_ sender: Any?) { tabs.newTab() }
    @objc func nextTab(_ sender: Any?) { tabs.step(1) }
    @objc func previousTab(_ sender: Any?) { tabs.step(-1) }
    /// The menu item's tag is the tab's number, from 1. As in browsers, 9 is always the last.
    @objc func selectTab(_ sender: NSMenuItem) { tabs.select(sender.tag == 9 ? tabs.tabs.count - 1 : sender.tag - 1) }

    /// Closing the only tab of a pane closes the pane. Closing the only tab of all when it is already empty closes the window.
    @objc func closeTab(_ sender: Any?) {
        if panes.panes.count == 1, tabs.tabs.count == 1, content.item == nil { window?.performClose(sender) } else { tabs.close(tabs.selected) }
    }

    @objc func embedFile(_ sender: Any?) {
        guard editor.note != nil, let window else { return }
        let editor = editor
        AttachmentImporter.choose(in: window, startingAt: folder) { editor.embed($0, at: editor.textView.selectedRange().location) }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if let isOn = validatePaneItem(item) ?? validateCitations(item) { return isOn }
        return switch item.action {
        case #selector(newNote(_:)), #selector(newFolder(_:)), #selector(newTab(_:)), #selector(toggleDrawbridge(_:)), #selector(showTasks(_:)), #selector(addTask(_:)),
             #selector(showDaily(_:)), #selector(openPlanner(_:)), #selector(openDay(_:)), #selector(openNextDay(_:)), #selector(carryOverToToday(_:)), #selector(newNoteFromTemplate(_:)), #selector(newDatabase(_:)): folder != nil
        case #selector(nextTab(_:)), #selector(previousTab(_:)): tabs.tabs.count > 1
        case #selector(saveNote(_:)), #selector(togglePin(_:)), #selector(renameFile(_:)): content.file != nil
        case #selector(placeDrawbridge(_:)): placeItem(item)
        case #selector(embedFile(_:)), #selector(embedNewDatabase(_:)), #selector(insertTemplate(_:)), #selector(saveAsTemplate(_:)): editor.note != nil
        default: true
        }
    }

    @objc private func shortcutsChanged() { showDrawbridgeButton() }

    /// Text fields are typed in a hardened editor.
    func windowWillReturnFieldEditor(_ sender: NSWindow, to client: Any?) -> Any? { client as? NSTextField === drawbridge.view.field ? drawbridge.editor : client is PlannerField ? plannerEditor : nil }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        NSApp.terminate(nil)
        return false
    }
}
