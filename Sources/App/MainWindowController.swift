import AppKit
import UniformTypeIdentifiers

final class MainWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate, NSMenuItemValidation, SidebarDelegate {
    private static let bookmarkKey = "folderBookmark"

    let sidebar = SidebarController()
    let content = ContentController()
    var editor: EditorController { content.editor }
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
        let right = NSSplitViewItem(viewController: content)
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
        editor.embeds.onOpen = { [weak self] url in
            guard let self, self.sidebar(open: url) else { return }
            self.sidebar.setOpenNote(url, reveal: true)
            self.content.focus()
        }
    }

    required init?(coder: NSCoder) { nil }

    // MARK: Folder

    @objc func chooseFolder(_ sender: Any?) {
        guard content.save(), let window else { return }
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
        content.close()
        editor.resolver = EmbedResolver(root: url)
        sidebar.show(url)
        watcher = FolderWatcher(url) { [weak self] in
            self?.sidebar.refresh()
            self?.content.diskChanged()
            self?.syncNote()
        }
        syncNote()
        window?.makeFirstResponder(sidebar.outline)
    }

    /// Matches the title and the sidebar to the note that is open.
    private func syncNote() {
        let note = content.file
        window?.title = note.map(Self.title) ?? folder?.lastPathComponent ?? "Ragstone"
        window?.subtitle = note == nil ? "" : folder?.lastPathComponent ?? ""
        sidebar.setOpenNote(note)
    }

    private static func title(_ url: URL) -> String { FileNode(url: url, isFolder: false).title }

    // MARK: Sidebar

    func sidebar(open url: URL) -> Bool {
        guard content.save() else { return false }
        do {
            try content.open(url)
            window?.title = Self.title(url)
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

    func sidebarWillChangeFiles() -> Bool { content.save() }

    func sidebar(moved old: URL, to new: URL) {
        if let note = content.file, let moved = SidebarController.path(note, movedFrom: old, to: new) { content.moved(to: moved) }
        syncNote()
    }

    func sidebar(trashed url: URL) {
        if let note = content.file, SidebarController.path(note, movedFrom: url, to: url) != nil { content.close() }
        syncNote()
    }

    // MARK: Commands

    @objc func newNote(_ sender: Any?) { sidebar.newNote(sender) }
    @objc func newFolder(_ sender: Any?) { sidebar.newFolder(sender) }
    @objc func saveNote(_ sender: Any?) { _ = content.save() }
    @objc func focusEditor(_ sender: Any?) { content.focus() }
    @objc func toggleSidebar(_ sender: Any?) { split.toggleSidebar(sender) }

    @objc func embedFile(_ sender: Any?) {
        guard editor.note != nil, let window else { return }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.pdf, .audio, .movie]
        panel.directoryURL = folder
        panel.prompt = "Embed"
        panel.message = "Choose PDF, audio or video files. Files from outside this folder are copied into Attachments."
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK else { return }
            let files = panel.urls.filter { FileKind($0) != nil }
            if files.count < panel.urls.count {
                let alert = NSAlert()
                alert.messageText = "Some files can’t be embedded"
                alert.informativeText = "Ragstone plays MP3, M4A, AAC, WAV, AIFF, CAF, FLAC, MP4, M4V and MOV files, and shows PDFs."
                alert.runModal()
            }
            if !files.isEmpty { self.editor.embed(files, at: self.editor.textView.selectedRange().location) }
        }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(newNote(_:)), #selector(newFolder(_:)): folder != nil
        case #selector(saveNote(_:)): content.file != nil
        case #selector(embedFile(_:)): editor.note != nil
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
