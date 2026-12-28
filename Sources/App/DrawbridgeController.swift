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
    var onChangeTask: (TaskItem, TaskChange) -> Void = { _, _ in }
    var onAddTask: (String, Day?) -> Void = { _, _ in }
    /// Changes to the notes for days.
    var onDaily: (DrawbridgeResult.Action) -> Void = { _ in }
    var onClose: () -> Void = {}

    let view = DrawbridgeView()
    private lazy var panel = makePanel()
    private let editor = PrivateTextView.forFields()
    private weak var parent: NSWindow?
    private(set) var rows: [Row] = []
    /// The lists opened from a result, each with the row it was opened from.
    var trail: [(list: DrawbridgeList, row: Int)] = []
    /// The group of search results being shown whole.
    var only: String?
    private(set) var slab = Slab(rawValue: Session.defaults.string(forKey: "slab") ?? "") ?? .coffer
    /// Folders open on the Coffer slab, by path.
    var openFolders: Set<String> = []
    var taskView = TaskView.saved(in: Session.defaults) { didSet { taskView.save(in: Session.defaults) } }
    /// Groups on the Tasks slab that are shown whole, by title.
    var wholeGroups: Set<String> = []

    /// The day on the Daily slab, and what today was when it was chosen.
    var day = Day.today() { didSet { chosenOn = .today() } }
    private var chosenOn = Day.today()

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
        panel.onSpace = { [weak self] in self?.space() ?? false }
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
        if chosenOn != .today() { day = .today() }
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

    func typed() {
        trail = []
        only = nil
        show()
    }

    func show(_ slab: Slab) {
        self.slab = slab
        Session.defaults.set(slab.rawValue, forKey: "slab")
        type("")
    }

    /// Whether a slab is showing, and not results.
    var isOnSlab: Bool { trail.isEmpty && view.field.stringValue.isEmpty }

    /// The notes changed while the Drawbridge was open.
    func refresh() {
        if isOpen { show(keeping: view.table.selectedRow) }
    }

    /// `row` is chosen if there is one, and -1 is none.
    func show(keeping row: Int? = nil) {
        guard var search = search() else { return }
        (search.taskView, search.day, search.isDaily) = (taskView, day, slab == .daily)
        let text = view.field.stringValue
        let groups = trail.last.map { search.groups($0.list) } ?? (isOnSlab ? search.groups(on: slab, open: slab == .tasks ? wholeGroups : openFolders) : search.groups(for: text, only: only))
        rows = groups.flatMap { group -> [Row] in
            var rows = (group.title.isEmpty ? [] : [Row.header(group.heading)]) + group.results.map(Row.result)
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

    func result(at row: Int) -> DrawbridgeResult? {
        guard rows.indices.contains(row), case .result(let result) = rows[row] else { return nil }
        return result
    }

    /// Chooses the first result from `row`, looking up or down past headers.
    func select(_ row: Int, step: Int) {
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

    func leaveList() {
        view.table.deselectAll(nil)
        if !rows.isEmpty { view.table.scrollRowToVisible(0) }
    }
}
