import AppKit

final class MainWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate, NSMenuItemValidation, SidebarDelegate {
    let sidebar = SidebarController()
    let tabs = TabsController()
    /// What the chosen tab holds.
    var content: ContentController { tabs.current }
    var editor: EditorController { content.editor }
    let drawbridge = DrawbridgeController()
    let usage = Usage(Session.defaults)
    let pins = Pins(Session.defaults)
    private let split = NSSplitViewController()
    private var folder: URL?
    private var watcher: FolderWatcher?
    let linkUpdater = LinkUpdater()
    /// What the notes hold: their text, headings, tags, properties, links and tasks.
    private(set) var indexer: Indexer?

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 720),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        super.init(window: window)
        let left = NSSplitViewItem(sidebarWithViewController: sidebar)
        left.minimumThickness = 180
        left.maximumThickness = 420
        let right = NSSplitViewItem(viewController: tabs)
        right.minimumThickness = 380
        split.addSplitViewItem(left)
        split.addSplitViewItem(right)
        window.contentViewController = split
        window.setContentSize(NSSize(width: 1080, height: 720))
        window.title = "Ragstone"
        // Keeps window contents out of the system's saved application state.
        window.isRestorable = false
        window.delegate = self
        let toolbar = NSToolbar(identifier: "main")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.center()
        window.setFrameAutosaveName("Main")
        sidebar.delegate = self
        tabs.onChange = { [weak self] in self?.syncNote() }
        // The note stays open beside the file it embeds.
        tabs.onOpenEmbed = { [weak self] url in
            guard let self, self.sidebar(open: url) else { return }
            self.sidebar.setOpenNote(url, reveal: true)
            self.content.focus()
        }
        setUpDrawbridge()
        tabs.onFollow = { [weak self] in self?.follow($0) }
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(shortcutsChanged), name: ShortcutStore.changed, object: nil)
        themeChanged()
    }

    required init?(coder: NSCoder) { nil }

    /// The title bar and sidebar. Everything else listens for itself.
    @objc private func themeChanged() {
        let theme = Theme.current
        window?.titlebarAppearsTransparent = theme.hasOwnChrome
        window?.backgroundColor = theme.color(.chrome)
        sidebar.setBackground(theme.hasOwnChrome ? theme.color(.sidebar) : nil)
    }

    // MARK: Folder

    @objc func chooseFolder(_ sender: Any?) {
        guard tabs.saveAll(), let window else { return }
        FolderAccess.choose(in: window) { [weak self] in self?.use($0) }
    }

    func reopenLastFolder() {
        if let url = FolderAccess.reopen() { use(url, restoringTabs: true) }
    }

    func use(_ url: URL, restoringTabs: Bool = false) {
        let finder = FileFinder(root: url)
        // Read this first, because resetting the tabs records that none are open.
        let session = restoringTabs ? Session.load(finder) : nil
        if let old = folder, old != url { old.stopAccessingSecurityScopedResource() }
        folder = url
        sidebar.show(url)
        tabs.reset(finder)
        let indexer = Indexer(root: url)
        self.indexer = indexer
        usage.use(folder: url.path)
        pins.use(folder: url.path)
        indexer.onChange = { [weak self] in self?.drawbridge.refresh() }
        indexer.refresh()
        watcher = FolderWatcher(url) { [weak self] in
            indexer.refresh()
            self?.sidebar.refresh()
            // Look for the files again first, so that links and embeds see what is there now.
            finder.refresh { self?.tabs.diskChanged() }
        }
        window?.makeFirstResponder(sidebar.outline)
        if let session {
            tabs.restore(session)
            sidebar.setOpenNote(content.file, reveal: true)
            content.focus()
        }
    }

    /// Matches the title and the sidebar to the chosen tab.
    private func syncNote() {
        let note = content.file
        window?.title = note.map(Self.title) ?? folder?.lastPathComponent ?? "Ragstone"
        window?.subtitle = note == nil ? "" : folder?.lastPathComponent ?? ""
        sidebar.setOpenNote(note)
        if let folder { tabs.session.save(for: folder) }
    }

    private static func title(_ url: URL) -> String { FileNode(url: url, isFolder: false).title }

    // MARK: Sidebar

    func sidebar(open url: URL) -> Bool {
        do {
            try tabs.open(url)
            if let folder { usage.record(.note, String(url.path.dropFirst(folder.path.count + 1))) }
            return true
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "“\(url.lastPathComponent)” could not be opened"
            alert.informativeText = error.localizedDescription
            if let window { alert.beginSheetModal(for: window) }
            return false
        }
    }

    func sidebarWillChangeFiles() -> Bool {
        linkUpdater.wait()
        return tabs.saveAll()
    }

    func sidebar(moved old: URL, to new: URL) {
        tabs.moved(old, to: new)
        if let folder {
            let path = { (url: URL) in String(url.path.dropFirst(folder.path.count + 1)) }
            let move = Move(old: path(old), new: path(new))
            usage.apply(move)
            pins.apply(move)
        }
        updateLinks(from: old, to: new)
    }

    func sidebar(trashed url: URL) { tabs.trashed(url) }

    // MARK: Commands

    @objc func newNote(_ sender: Any?) { sidebar.newNote(sender) }
    @objc func newFolder(_ sender: Any?) { sidebar.newFolder(sender) }
    @objc func saveNote(_ sender: Any?) { _ = content.save() }
    @objc func focusEditor(_ sender: Any?) { content.focus() }
    @objc func toggleSidebar(_ sender: Any?) { split.toggleSidebar(sender) }
    func showSidebar() { split.splitViewItems.first?.isCollapsed = false }

    @objc func newTab(_ sender: Any?) { tabs.newTab() }
    @objc func nextTab(_ sender: Any?) { tabs.step(1) }
    @objc func previousTab(_ sender: Any?) { tabs.step(-1) }
    /// The menu item's tag is the tab's number, from 1. As in browsers, 9 is always the last.
    @objc func selectTab(_ sender: NSMenuItem) { tabs.select(sender.tag == 9 ? tabs.tabs.count - 1 : sender.tag - 1) }

    /// Closing the only tab when it is already empty closes the window.
    @objc func closeTab(_ sender: Any?) {
        if tabs.tabs.count == 1, content.file == nil { window?.performClose(sender) } else { tabs.close(tabs.selected) }
    }

    @objc func embedFile(_ sender: Any?) {
        guard editor.note != nil, let window else { return }
        let editor = editor
        AttachmentImporter.choose(in: window, startingAt: folder) { editor.embed($0, at: editor.textView.selectedRange().location) }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(newNote(_:)), #selector(newFolder(_:)), #selector(newTab(_:)), #selector(toggleDrawbridge(_:)), #selector(showTasks(_:)), #selector(addTask(_:)),
             #selector(showDaily(_:)), #selector(openDay(_:)), #selector(openNextDay(_:)), #selector(carryOverToToday(_:)): folder != nil
        case #selector(nextTab(_:)), #selector(previousTab(_:)): tabs.tabs.count > 1
        case #selector(saveNote(_:)), #selector(togglePin(_:)): content.file != nil
        case #selector(embedFile(_:)): editor.note != nil
        default: true
        }
    }

    // MARK: Toolbar

    private static let newNoteItem = NSToolbarItem.Identifier("newNote")
    private static let drawbridgeItem = NSToolbarItem.Identifier("drawbridge")

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .sidebarTrackingSeparator, .flexibleSpace, Self.drawbridgeItem, Self.newNoteItem]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar: Bool) -> NSToolbarItem? {
        guard id == Self.newNoteItem || id == Self.drawbridgeItem else { return nil }
        let isDrawbridge = id == Self.drawbridgeItem
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = isDrawbridge ? "Drawbridge" : "New Note"
        showShortcut(on: item)
        item.image = NSImage(systemSymbolName: isDrawbridge ? "magnifyingglass" : "square.and.pencil", accessibilityDescription: item.label)
        item.isBordered = true
        item.target = self
        item.action = isDrawbridge ? #selector(toggleDrawbridge(_:)) : #selector(newNote(_:))
        return item
    }

    private func showShortcut(on item: NSToolbarItem) {
        let id = item.itemIdentifier == Self.drawbridgeItem ? "app:drawbridge" : "app:new-note"
        item.toolTip = item.label + (ShortcutStore.shared.shortcut(for: id).map { " (\($0.symbols))" } ?? "")
    }

    @objc private func shortcutsChanged() {
        window?.toolbar?.items.filter { [Self.newNoteItem, Self.drawbridgeItem].contains($0.itemIdentifier) }.forEach(showShortcut)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        NSApp.terminate(nil)
        return false
    }
}
