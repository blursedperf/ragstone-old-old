import AppKit

final class MainWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate, NSMenuItemValidation, SidebarDelegate {
    private static let bookmarkKey = "folderBookmark"

    let sidebar = SidebarController()
    let editor = EditorController()
    private let split = NSSplitViewController()
    private var folder: URL?
    private var watcher: FolderWatcher?

    init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 720),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        super.init(window: window)
        let left = NSSplitViewItem(sidebarWithViewController: sidebar)
        left.minimumThickness = 180
        left.maximumThickness = 420
        let right = NSSplitViewItem(viewController: editor)
        right.minimumThickness = 380
        split.addSplitViewItem(left)
        split.addSplitViewItem(right)
        window.contentViewController = split
        window.setContentSize(NSSize(width: 1080, height: 720))
        window.title = "Cloister"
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
    }

    required init?(coder: NSCoder) { nil }

    // MARK: Folder

    @objc func chooseFolder(_ sender: Any?) {
        guard editor.save(), let window else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "Choose"
        panel.message = "Choose the folder that holds your notes."
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            // Remembers permission for this one folder, inside the app's own container.
            if let bookmark = try? url.bookmarkData(options: .withSecurityScope) {
                UserDefaults.standard.set(bookmark, forKey: Self.bookmarkKey)
            }
            self?.use(url)
        }
    }

    func reopenLastFolder() {
        guard let bookmark = UserDefaults.standard.data(forKey: Self.bookmarkKey) else { return }
        var stale = false
        // Without UI or mounting, so a bookmark can never cause a network volume to be contacted.
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI, .withoutMounting],
                                 bookmarkDataIsStale: &stale), url.startAccessingSecurityScopedResource() else { return }
        if stale, let fresh = try? url.bookmarkData(options: .withSecurityScope) {
            UserDefaults.standard.set(fresh, forKey: Self.bookmarkKey)
        }
        use(url)
    }

    func use(_ url: URL) {
        if let old = folder, old != url { old.stopAccessingSecurityScopedResource() }
        folder = url
        editor.close(hasFolder: true)
        sidebar.show(url)
        watcher = FolderWatcher(url) { [weak self] in
            self?.sidebar.refresh()
            self?.editor.diskChanged()
            self?.syncNote()
        }
        syncNote()
        window?.makeFirstResponder(sidebar.outline)
    }

    /// Matches the title and the sidebar to the note that is open.
    private func syncNote() {
        let note = editor.note
        window?.title = note?.deletingPathExtension().lastPathComponent ?? folder?.lastPathComponent ?? "Cloister"
        window?.subtitle = note == nil ? "" : folder?.lastPathComponent ?? ""
        sidebar.setOpenNote(note)
    }

    // MARK: Sidebar

    func sidebar(open url: URL) -> Bool {
        guard editor.save() else { return false }
        do {
            try editor.open(url)
            window?.title = url.deletingPathExtension().lastPathComponent
            window?.subtitle = folder?.lastPathComponent ?? ""
            return true
        } catch {
            let alert = NSAlert(error: error)
            alert.messageText = "“\(url.lastPathComponent)” could not be opened"
            alert.informativeText = error.localizedDescription
            if let window { alert.beginSheetModal(for: window) }
            return false
        }
    }

    func sidebarWillChangeFiles() -> Bool { editor.save() }

    func sidebar(moved old: URL, to new: URL) {
        if let note = editor.note, let moved = SidebarController.path(note, movedFrom: old, to: new) { editor.noteMoved(to: moved) }
        syncNote()
    }

    func sidebar(trashed url: URL) {
        if let note = editor.note, SidebarController.path(note, movedFrom: url, to: url) != nil { editor.close(hasFolder: true) }
        syncNote()
    }

    // MARK: Commands

    @objc func newNote(_ sender: Any?) { sidebar.newNote(sender) }
    @objc func newFolder(_ sender: Any?) { sidebar.newFolder(sender) }
    @objc func saveNote(_ sender: Any?) { editor.save() }
    @objc func focusEditor(_ sender: Any?) { if editor.note != nil { window?.makeFirstResponder(editor.textView) } }
    @objc func toggleSidebar(_ sender: Any?) { split.toggleSidebar(sender) }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(newNote(_:)), #selector(newFolder(_:)): folder != nil
        case #selector(saveNote(_:)): editor.note != nil
        default: true
        }
    }

    // MARK: Toolbar

    private static let newNoteItem = NSToolbarItem.Identifier("newNote")

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .sidebarTrackingSeparator, .flexibleSpace, Self.newNoteItem]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar: Bool) -> NSToolbarItem? {
        guard id == Self.newNoteItem else { return nil }
        let item = NSToolbarItem(itemIdentifier: id)
        item.label = "New Note"
        item.toolTip = "New note (⌘N)"
        item.image = NSImage(systemSymbolName: "square.and.pencil", accessibilityDescription: "New note")
        item.isBordered = true
        item.target = self
        item.action = #selector(newNote(_:))
        return item
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        NSApp.terminate(nil)
        return false
    }
}
