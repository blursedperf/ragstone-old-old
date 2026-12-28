import AppKit

protocol SidebarDelegate: AnyObject {
    /// Returns false if the file could not be opened.
    func sidebar(open url: URL) -> Bool
    func sidebar(moved old: URL, to new: URL)
    func sidebarWillChangeFiles() -> Bool
    func sidebar(trashed url: URL)
}

final class SidebarController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate, NSTextFieldDelegate, NSMenuDelegate {
    weak var delegate: SidebarDelegate?
    let outline = NSOutlineView()
    private(set) var root: FileNode?
    private var openNote: URL?
    private var renaming: FileNode?
    private var isSettingSelection = false

    override func loadView() {
        let column = NSTableColumn(identifier: .init("name"))
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.style = .sourceList
        outline.rowSizeStyle = .custom // other styles resize the icons unevenly
        outline.rowHeight = 26
        outline.autosaveExpandedItems = false
        outline.dataSource = self
        outline.delegate = self
        outline.setAccessibilityLabel("Notes")
        let menu = NSMenu()
        menu.delegate = self
        menu.allowsContextMenuPlugIns = false
        outline.menu = menu

        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        view = scroll
    }

    /// Nil leaves the system's translucent sidebar.
    func setBackground(_ color: NSColor?) {
        guard let scroll = view as? NSScrollView else { return }
        scroll.drawsBackground = color != nil
        if let color { scroll.backgroundColor = color }
    }

    // MARK: Contents

    func show(_ folder: URL?) {
        root = folder.map { FileNode(url: $0, isFolder: true) }
        openNote = nil
        outline.reloadData()
    }

    func refresh() {
        // Reloading would end a rename that is in progress. Its end refreshes anyway.
        guard renaming == nil, root?.refresh() == true else { return }
        outline.reloadData()
        selectOpenNote()
    }

    func setOpenNote(_ url: URL?, reveal: Bool = false) {
        openNote = url
        if reveal, let url { _ = node(for: url, reveal: true) }
        selectOpenNote()
    }

    /// Chooses a folder, and gives the list the keyboard.
    func reveal(_ url: URL) {
        guard let node = node(for: url, reveal: true), outline.row(forItem: node) >= 0 else { return }
        outline.expandItem(node)
        outline.selectRowIndexes([outline.row(forItem: node)], byExtendingSelection: false)
        outline.scrollRowToVisible(outline.selectedRow)
        view.window?.makeFirstResponder(outline)
    }

    private func selectOpenNote() {
        isSettingSelection = true
        defer { isSettingSelection = false }
        if let openNote, let node = node(for: openNote, reveal: false), outline.row(forItem: node) >= 0 {
            outline.selectRowIndexes([outline.row(forItem: node)], byExtendingSelection: false)
        } else {
            outline.deselectAll(nil)
        }
    }

    private func node(for url: URL, reveal: Bool) -> FileNode? {
        guard var node = root else { return nil }
        let parts = url.path.dropFirst(node.url.path.count).split(separator: "/")
        for part in parts {
            guard reveal || node.loaded != nil, let next = node.children.first(where: { $0.name == part }) else { return nil }
            if reveal, node !== root { outline.expandItem(node) }
            node = next
        }
        return node
    }

    private func children(_ item: Any?) -> [FileNode] { ((item as? FileNode) ?? root)?.children ?? [] }

    func outlineView(_ v: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int { children(item).count }
    func outlineView(_ v: NSOutlineView, child index: Int, ofItem item: Any?) -> Any { children(item)[index] }
    func outlineView(_ v: NSOutlineView, isItemExpandable item: Any) -> Bool { (item as? FileNode)?.isFolder == true }

    func outlineView(_ v: NSOutlineView, viewFor column: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? FileNode else { return nil }
        let id = NSUserInterfaceItemIdentifier("cell")
        let cell = v.makeView(withIdentifier: id, owner: nil) as? NSTableCellView ?? makeCell(id)
        cell.textField?.stringValue = node.title
        cell.textField?.toolTip = node.name
        let kind = switch node.kind {
        case nil: "Folder"
        case .note: "Note"
        case .pdf: "PDF"
        case .audio: "Audio"
        case .video: "Video"
        }
        cell.imageView?.image = NSImage(systemSymbolName: node.kind.symbol, accessibilityDescription: kind)
        return cell
    }

    private func makeCell(_ id: NSUserInterfaceItemIdentifier) -> NSTableCellView {
        let cell = NSTableCellView()
        cell.identifier = id
        let image = NSImageView()
        image.symbolConfiguration = .init(pointSize: 13, weight: .regular)
        image.imageScaling = .scaleNone
        let text = NSTextField(labelWithString: "")
        text.lineBreakMode = .byTruncatingTail
        text.delegate = self
        for v in [image, text] {
            v.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(v)
        }
        cell.imageView = image
        cell.textField = text
        NSLayoutConstraint.activate([
            image.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 2),
            image.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            image.widthAnchor.constraint(equalToConstant: 18),
            text.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 5),
            text.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -2),
            text.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !isSettingSelection, renaming == nil else { return }
        // Command-clicking the open file would leave nothing selected.
        if outline.selectedRow < 0 { return selectOpenNote() }
        guard let node = outline.item(atRow: outline.selectedRow) as? FileNode,
              !node.isFolder, node.url != openNote else { return }
        if delegate?.sidebar(open: node.url) == true { openNote = node.url } else { selectOpenNote() }
    }

    // MARK: Making, renaming and removing

    private var target: FileNode? {
        let row = outline.clickedRow >= 0 ? outline.clickedRow : outline.selectedRow
        return outline.item(atRow: row) as? FileNode
    }

    /// The folder for a new item: the chosen folder, or the one that holds the chosen note.
    private var targetFolder: URL? {
        guard let root else { return nil }
        guard let node = target else { return root.url }
        return node.isFolder ? node.url : node.url.deletingLastPathComponent()
    }

    @objc func newNote(_ sender: Any?) { create(folder: false) }
    @objc func newFolder(_ sender: Any?) { create(folder: true) }

    private func create(folder: Bool) {
        guard let parent = targetFolder, delegate?.sidebarWillChangeFiles() == true else { return }
        let url = NoteIO.freeURL(in: parent, base: folder ? "New Folder" : "Untitled", ext: folder ? nil : "md")
        do {
            if folder {
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
            } else {
                try Data().write(to: url, options: .withoutOverwriting)
            }
        } catch { return report(error) }
        refresh()
        guard let node = node(for: url, reveal: true) else { return }
        if let holder = outline.parent(forItem: node) { outline.expandItem(holder) }
        if !folder, delegate?.sidebar(open: url) == true { openNote = url }
        let row = outline.row(forItem: node)
        guard row >= 0 else { return }
        isSettingSelection = true
        outline.selectRowIndexes([row], byExtendingSelection: false)
        isSettingSelection = false
        beginRename(node)
    }

    @objc func renameItem(_ sender: Any?) {
        if let node = target { beginRename(node) }
    }

    private func beginRename(_ node: FileNode) {
        let row = outline.row(forItem: node)
        guard row >= 0 else { return }
        outline.scrollRowToVisible(row)
        guard let field = (outline.view(atColumn: 0, row: row, makeIfNecessary: true) as? NSTableCellView)?.textField else { return }
        renaming = node
        field.isEditable = true
        // This also makes the field first responder. Doing that separately would end the edit at once.
        field.selectText(nil)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        guard command == #selector(cancelOperation(_:)), let node = renaming else { return false }
        control.stringValue = node.title
        view.window?.makeFirstResponder(outline)
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard let field = notification.object as? NSTextField, let node = renaming else { return }
        field.isEditable = false
        renaming = nil
        rename(node, to: field.stringValue)
        root?.refresh()
        outline.reloadData()
        selectOpenNote()
        // Return moves on to writing. A click elsewhere has already chosen its own target.
        if node.kind == .note, (notification.userInfo?["NSTextMovement"] as? Int) == NSTextMovement.return.rawValue {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.openNote != nil else { return }
                NSApp.sendAction(#selector(MainWindowController.focusEditor(_:)), to: nil, from: self)
            }
        }
    }

    private func rename(_ node: FileNode, to raw: String) {
        do {
            var name = try NoteIO.validName(raw)
            if !node.isFolder, FileKind(ext: (name as NSString).pathExtension) != node.kind {
                name += "." + node.url.pathExtension
            }
            guard name != node.name else { return }
            let new = node.url.deletingLastPathComponent().appendingPathComponent(name, isDirectory: node.isFolder)
            guard delegate?.sidebarWillChangeFiles() == true else { return }
            // RENAME_EXCL refuses to replace an existing item, with no gap between check and move.
            // A change of letter case alone finds itself on a case-insensitive disk, so allow that.
            let sameItem = name.lowercased() == node.name.lowercased()
            guard renamex_np(node.url.path, new.path, sameItem ? 0 : UInt32(RENAME_EXCL)) == 0 else {
                throw errno == EEXIST ? NoteError.exists : NoteError.system(errno)
            }
            if let openNote, let moved = Self.path(openNote, movedFrom: node.url, to: new) { self.openNote = moved }
            delegate?.sidebar(moved: node.url, to: new)
        } catch { report(error) }
    }

    /// Where `url` ends up when `old`, or a folder that holds it, becomes `new`.
    static func path(_ url: URL, movedFrom old: URL, to new: URL) -> URL? {
        if url.path == old.path { return new }
        guard url.path.hasPrefix(old.path + "/") else { return nil }
        return new.appendingPathComponent(String(url.path.dropFirst(old.path.count + 1)))
    }

    @objc func trashItem(_ sender: Any?) {
        guard let node = target, delegate?.sidebarWillChangeFiles() == true else { return }
        do {
            try FileManager.default.trashItem(at: node.url, resultingItemURL: nil)
            if let openNote, Self.path(openNote, movedFrom: node.url, to: node.url) != nil { self.openNote = nil }
            delegate?.sidebar(trashed: node.url)
            refresh()
        } catch { report(error) }
    }

    @objc func revealInFinder(_ sender: Any?) {
        if let url = target?.url ?? root?.url { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    }

    private func report(_ error: Error) {
        let alert = NSAlert(error: error)
        if let window = view.window { alert.beginSheetModal(for: window) } else { alert.runModal() }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard root != nil else { return }
        func add(_ title: String, _ action: Selector) { menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self }
        add("New Note", #selector(newNote(_:)))
        add("New Folder", #selector(newFolder(_:)))
        if outline.clickedRow >= 0 {
            menu.addItem(.separator())
            add("Rename", #selector(renameItem(_:)))
            add("Move to Trash", #selector(trashItem(_:)))
        }
        menu.addItem(.separator())
        add("Show in Finder", #selector(revealInFinder(_:)))
    }
}
