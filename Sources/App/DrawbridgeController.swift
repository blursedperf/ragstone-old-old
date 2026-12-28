import AppKit

/// The Drawbridge: a tray that comes down from the top of the window, to find a note, run a command
/// or make something from the keyboard. Escape goes back to the note, with the caret as it was.
final class DrawbridgeController: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    enum Row { case header(String), result(DrawbridgeResult) }

    /// What there is to search now.
    var search: () -> DrawbridgeSearch? = { nil }
    var onPerform: (DrawbridgeResult.Action) -> Void = { _ in }
    /// Puts text in the note. Returns false if there is no note to put it in.
    var onInsert: (String) -> Bool = { _ in false }
    /// Changes the note's outline at a line. Returns the heading's new line, or nil if it can't be done.
    var onOutline: (Outline.Change, Int) -> Int? = { _, _ in nil }
    var onClose: () -> Void = {}

    let view = DrawbridgeView()
    private lazy var panel = makePanel()
    private let editor = PrivateTextView.forFields()
    private weak var parent: NSWindow?
    private(set) var rows: [Row] = []
    private var list: DrawbridgeList?
    /// The group being shown whole.
    private var only: String?
    private(set) var slab = Slab(rawValue: Session.defaults.string(forKey: "slab") ?? "") ?? .coffer
    /// Folders open on the Coffer slab, by path.
    private var openFolders: Set<String> = []

    var isOpen: Bool { parent != nil }

    private func makePanel() -> NSPanel {
        let panel = DrawbridgePanel(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isRestorable = false
        panel.animationBehavior = .none
        panel.contentView = view
        panel.delegate = self
        panel.onNumber = { [weak self] n in
            guard let self, Slab.allCases.indices.contains(n - 1) else { return false }
            self.show(Slab.allCases[n - 1])
            return true
        }
        view.tabs.onChoose = { [weak self] in self?.show($0) }
        panel.setAccessibilityLabel("Drawbridge")
        view.field.delegate = self
        view.table.dataSource = self
        view.table.delegate = self
        view.table.target = self
        view.table.action = #selector(clicked)
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        return panel
    }

    // MARK: Opening and closing

    func open(over window: NSWindow, typing text: String = "") {
        parent = window
        type(text)
        place()
        if panel.parent == nil {
            window.addChildWindow(panel, ordered: .above)
            NotificationCenter.default.addObserver(self, selector: #selector(place), name: NSWindow.didResizeNotification, object: window)
        }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(view.field)
        view.field.currentEditor()?.selectedRange = NSRange(location: text.utf16.count, length: 0)
    }

    func close() {
        guard let window = parent else { return }
        let hadKeyboard = panel.isKeyWindow
        parent = nil // First, because giving up the keyboard also calls this.
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResizeNotification, object: window)
        window.removeChildWindow(panel)
        panel.orderOut(nil)
        if hadKeyboard { window.makeKey() }
        rows = []
        onClose()
    }

    /// Under the title bar, in the middle, as wide as a line of a note.
    @objc private func place() {
        guard let parent else { return }
        let room = parent.convertToScreen(parent.contentLayoutRect)
        let size = NSSize(width: min(720, room.width - 32), height: (room.height * 0.7).rounded())
        panel.setFrame(NSRect(x: (room.midX - size.width / 2).rounded(), y: room.maxY - size.height, width: size.width, height: size.height), display: true)
        view.table.sizeLastColumnToFit()
    }

    func windowDidResignKey(_ notification: Notification) { close() }
    func windowWillReturnFieldEditor(_ sender: NSWindow, to client: Any?) -> Any? { editor }

    @objc private func themeChanged() {
        view.needsDisplay = true
        if isOpen { show() }
    }

    // MARK: What is shown

    func type(_ text: String) {
        view.field.stringValue = text
        typed()
    }

    func controlTextDidChange(_ notification: Notification) { typed() }

    private func typed() {
        list = nil
        only = nil
        show()
    }

    func show(_ slab: Slab) {
        self.slab = slab
        Session.defaults.set(slab.rawValue, forKey: "slab")
        type("")
    }

    /// Whether a slab is showing, and not results.
    private var isOnSlab: Bool { list == nil && view.field.stringValue.isEmpty }

    /// The notes changed while the Drawbridge was open.
    func refresh() {
        if isOpen { show(keeping: view.table.selectedRow) }
    }

    private func show(keeping row: Int? = nil) {
        guard let search = search() else { return }
        let text = view.field.stringValue
        let groups = list.map { [search.group($0)] } ?? (isOnSlab ? search.groups(on: slab, open: openFolders) : search.groups(for: text, only: only))
        rows = groups.flatMap { group -> [Row] in
            var rows = (group.title.isEmpty ? [] : [Row.header(group.title)]) + group.results.map(Row.result)
            if let total = group.total, total > group.results.count, only == nil {
                rows.append(.result(DrawbridgeResult(title: "Show all \(total)", icon: "chevron.down", action: .showAll(group.title))))
            }
            return rows
        }
        let empty = !rows.isEmpty ? nil : isOnSlab ? "Open a note to see its outline." : "Nothing found"
        view.show(mode: DrawbridgeMode.parse(text).0.title, slab: isOnSlab ? slab : nil, empty: empty)
        view.table.reloadData()
        // On a slab, nothing is chosen until the down arrow goes into it.
        let row = row ?? (isOnSlab ? -1 : 0)
        if row >= 0 { select(min(row, rows.count - 1), step: 1) } else { leaveList() }
    }

    /// The titles in the list, for the tests.
    var titles: [String] {
        rows.map { switch $0 { case .header(let title): "[\(title)]"; case .result(let result): result.title } }
    }

    var selected: DrawbridgeResult? { result(at: view.table.selectedRow) }

    private func result(at row: Int) -> DrawbridgeResult? {
        guard rows.indices.contains(row), case .result(let result) = rows[row] else { return nil }
        return result
    }

    /// Chooses the first result from `row`, looking up or down past headers.
    private func select(_ row: Int, step: Int) {
        var row = row
        while rows.indices.contains(row), case .header = rows[row] { row += step }
        guard rows.indices.contains(row) else {
            // Up from the first row goes back to the search box.
            if isOnSlab, step < 0 { leaveList() }
            return
        }
        view.table.selectRowIndexes([row], byExtendingSelection: false)
        // Keep the name of the first group in view.
        view.table.scrollRowToVisible(row == 1 ? 0 : row)
    }

    private func leaveList() {
        view.table.deselectAll(nil)
        if !rows.isEmpty { view.table.scrollRowToVisible(0) }
    }

    // MARK: Keys and clicks

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        if isOnSlab, slabKey(command) { return true }
        switch command {
        case #selector(NSResponder.moveDown(_:)): select(view.table.selectedRow + 1, step: 1)
        case #selector(NSResponder.moveUp(_:)): select(view.table.selectedRow - 1, step: -1)
        case #selector(NSResponder.moveToEndOfDocument(_:)), #selector(NSResponder.scrollToEndOfDocument(_:)): select(rows.count - 1, step: -1)
        case #selector(NSResponder.moveToBeginningOfDocument(_:)), #selector(NSResponder.scrollToBeginningOfDocument(_:)): select(0, step: 1)
        case #selector(NSResponder.pageDown(_:)), #selector(NSResponder.scrollPageDown(_:)): select(min(view.table.selectedRow + 10, rows.count - 1), step: -1)
        case #selector(NSResponder.pageUp(_:)), #selector(NSResponder.scrollPageUp(_:)): select(max(view.table.selectedRow - 10, 0), step: 1)
        case #selector(NSResponder.insertNewline(_:)): accept(inserting: NSApp.currentEvent?.modifierFlags.contains(.shift) == true)
        case #selector(NSResponder.cancelOperation(_:)): back()
        case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:)): break
        default: return false
        }
        return true
    }

    /// Left and right, which are free because nothing is typed, and Option with the arrows.
    private func slabKey(_ command: Selector) -> Bool {
        switch command {
        case #selector(NSResponder.moveLeft(_:)): if selected == nil { step(-1) } else { closeFolder() }
        case #selector(NSResponder.moveRight(_:)): if selected == nil { step(1) } else { openFolder() }
        case #selector(NSResponder.moveWordLeft(_:)): change(.promote)
        case #selector(NSResponder.moveWordRight(_:)): change(.demote)
        case #selector(NSResponder.moveToBeginningOfParagraph(_:)): change(.moveUp)
        case #selector(NSResponder.moveToEndOfParagraph(_:)): change(.moveDown)
        // Option-Up and Option-Down send these first.
        case #selector(NSResponder.moveBackward(_:)), #selector(NSResponder.moveForward(_:)): break
        default: return false
        }
        return true
    }

    private func step(_ offset: Int) {
        let all = Slab.allCases
        show(all[(all.firstIndex(of: slab)! + offset + all.count) % all.count])
    }

    private func openFolder() {
        guard let result = selected, let isOpen = result.isOpen, case .fold(let path) = result.action else { return }
        if isOpen { select(view.table.selectedRow + 1, step: 1) } else { fold(path) }
    }

    /// Closes a folder, or goes from something in a folder to the folder.
    private func closeFolder() {
        guard let result = selected else { return }
        if result.isOpen == true, case .fold(let path) = result.action { return fold(path) }
        let above = (0..<view.table.selectedRow).last { self.result(at: $0).map { $0.isOpen != nil && $0.indent < result.indent } == true }
        if let above, slab == .coffer { select(above, step: 1) }
    }

    private func fold(_ path: String) {
        openFolders.formSymmetricDifference([path])
        show(keeping: view.table.selectedRow)
    }

    /// Moves a section or changes its level, and stays on its heading.
    private func change(_ change: Outline.Change) {
        guard slab == .outline, case .open(_, let line?) = selected?.action else { return }
        guard let now = onOutline(change, line) else { return NSSound.beep() }
        show(keeping: view.table.selectedRow)
        let row = rows.firstIndex { if case .result(let r) = $0, case .open(_, now) = r.action { true } else { false } }
        if let row { select(row, step: 1) }
    }

    /// One step back: out of a list, then an empty search box, then the note.
    func back() {
        if list != nil || only != nil { typed() } else if isOnSlab, selected != nil { leaveList() } else if isOnSlab { close() } else { type("") }
    }

    @objc private func clicked() {
        guard view.table.clickedRow >= 0 else { return }
        accept(inserting: NSApp.currentEvent?.modifierFlags.contains(.shift) == true)
    }

    func accept(inserting: Bool = false) {
        guard let result = selected else { return }
        if inserting {
            guard let text = result.insert else { return NSSound.beep() }
            close()
            if !onInsert(text) { NSSound.beep() }
            return
        }
        switch result.action {
        case .none: break
        case .type(let text):
            type(text)
            view.field.currentEditor()?.selectedRange = NSRange(location: text.utf16.count, length: 0)
        case .show(let list):
            self.list = list
            show(keeping: 0)
        case .showAll(let group):
            only = group
            show()
        case .fold(let path): fold(path)
        default:
            close()
            onPerform(result.action)
        }
    }
}
