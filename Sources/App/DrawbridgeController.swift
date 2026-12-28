import AppKit

/// The Drawbridge: a tray that comes down from the top of the window, to find a note, run a command
/// or make something from the keyboard. Escape goes back to the note, with the caret as it was.
final class DrawbridgeController: NSObject, NSWindowDelegate, NSTextFieldDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private enum Row { case header(String), result(DrawbridgeResult) }

    /// What there is to search now.
    var search: () -> DrawbridgeSearch? = { nil }
    var onPerform: (DrawbridgeResult.Action) -> Void = { _ in }
    /// Puts text in the note. Returns false if there is no note to put it in.
    var onInsert: (String) -> Bool = { _ in false }
    var onClose: () -> Void = {}

    let view = DrawbridgeView()
    private lazy var panel = makePanel()
    private let editor = PrivateTextView.forFields()
    private weak var parent: NSWindow?
    private var rows: [Row] = []
    /// A list opened from a result, in place of the search.
    private var tag: String?
    /// The group being shown whole.
    private var only: String?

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

    // MARK: Results

    func type(_ text: String) {
        view.field.stringValue = text
        typed()
    }

    func controlTextDidChange(_ notification: Notification) { typed() }

    private func typed() {
        tag = nil
        only = nil
        show()
    }

    /// The notes changed while the Drawbridge was open.
    func refresh() {
        guard isOpen else { return }
        show(keeping: view.table.selectedRow)
    }

    private func show(keeping row: Int? = nil) {
        guard let search = search() else { return }
        let text = view.field.stringValue
        let (mode, _) = DrawbridgeMode.parse(text)
        let groups = tag.map { [search.notes(tagged: $0)] } ?? search.groups(for: text, only: only)
        rows = groups.flatMap { group -> [Row] in
            var rows: [Row] = [.header(group.title)] + group.results.map(Row.result)
            if group.total > group.results.count, only == nil, tag == nil {
                rows.append(.result(DrawbridgeResult(title: "Show all \(group.total)", icon: "chevron.down", action: .showAll(group.title))))
            }
            return rows
        }
        let isBlank = mode == .all && text.isEmpty
        view.show(mode: mode.title, empty: !rows.isEmpty ? nil : isBlank ? "Notes you open will be listed here." : "Nothing found")
        view.table.reloadData()
        select(row.map { min($0, rows.count - 1) } ?? 0, step: 1)
    }

    /// The titles in the list, for the tests.
    var titles: [String] {
        rows.map { switch $0 { case .header(let title): "[\(title)]"; case .result(let result): result.title } }
    }

    var selected: DrawbridgeResult? {
        guard rows.indices.contains(view.table.selectedRow), case .result(let result) = rows[view.table.selectedRow] else { return nil }
        return result
    }

    /// Chooses the first result from `row`, looking up or down past headers.
    private func select(_ row: Int, step: Int) {
        var row = row
        while rows.indices.contains(row), case .header = rows[row] { row += step }
        guard rows.indices.contains(row) else { return }
        view.table.selectRowIndexes([row], byExtendingSelection: false)
        // Keep the name of the first group in view.
        view.table.scrollRowToVisible(row == 1 ? 0 : row)
    }

    // MARK: Keys and clicks

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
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

    /// One step back: out of a list, then an empty search box, then the note.
    func back() {
        if tag != nil || only != nil { typed() } else if view.field.stringValue.isEmpty { close() } else { type("") }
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
        case .showTag(let name):
            tag = name
            show()
        case .showAll(let group):
            only = group
            show()
        default:
            close()
            onPerform(result.action)
        }
    }

    // MARK: List

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        switch rows[row] { case .header: DrawbridgeHeaderView.height; case .result(let result): DrawbridgeRowView.height(result) }
    }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] { case .header(let title): DrawbridgeHeaderView(title); case .result(let result): DrawbridgeRowView(result) }
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { DrawbridgeRowBackground() }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        if case .header = rows[row] { false } else { true }
    }
}
