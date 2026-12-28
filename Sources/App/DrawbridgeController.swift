import AppKit

/// The Drawbridge: a tray that comes down from the top of the window, or a sidebar, to find a note,
/// run a command or make something from the keyboard. Escape goes back to the note, with the caret as it was.
final class DrawbridgeController: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    enum Row { case header(String), result(DrawbridgeResult) }

    /// What there is to search now.
    var search: () -> DrawbridgeSearch? = { nil }
    var onPerform: (DrawbridgeResult.Action) -> Void = { _ in }
    /// Takes a Coffer off the list, by where it is.
    var onForget: (String) -> Void = { _ in }
    /// Puts text in the note. Returns false if there is no note to put it in.
    var onInsert: (String) -> Bool = { _ in false }
    /// Changes the note's outline at a line. Returns the heading's new line, or nil if it can't be done.
    var onOutline: (Outline.Change, Int) -> Int? = { _, _ in nil }
    var onChangeTask: (TaskItem, TaskChange) -> Void = { _, _ in }
    var onAddTask: (String, Day?) -> Void = { _, _ in }
    /// Changes to the notes for days.
    var onDaily: (DrawbridgeResult.Action) -> Void = { _ in }
    var onClose: () -> Void = {}
    /// As a sidebar, it is done with the keyboard.
    var onLeave: () -> Void = {}
    /// It went to another side of the window, or was opened, closed or folded.
    var onMove: (DrawbridgePosition) -> Void = { _ in }

    let view = DrawbridgeView()
    private lazy var panel = makePanel()
    let editor = DrawbridgeFieldEditor()
    /// Holds it as a sidebar.
    let dock = DrawbridgeDock()
    var position = DrawbridgeController.savedPosition()
    /// The window it belongs to.
    private(set) weak var home: NSWindow?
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

    var isOpen: Bool { isDocked ? !dock.isFolded : parent != nil }

    private func makePanel() -> NSPanel {
        let panel = DrawbridgePanel(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: true)
        panel.acceptsMouseMovedEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isRestorable = false
        panel.animationBehavior = .none
        panel.delegate = self
        panel.setAccessibilityLabel("Drawbridge")
        return panel
    }

    func setUp() {
        _ = PrivateTextView.forFields(editor)
        view.onNumber = { [weak self] n in
            guard let self, Slab.allCases.indices.contains(n - 1) else { return false }
            self.show(Slab.allCases[n - 1])
            return true
        }
        editor.onSpace = { [weak self] in self?.space() ?? false }
        view.tabs.onChoose = { [weak self] in self?.show($0) }
        view.field.delegate = self
        view.table.dataSource = self
        view.table.delegate = self
        view.table.target = self
        view.table.canClick = { [weak self] row in
            guard let self, self.rows.indices.contains(row), case .result(let result) = self.rows[row] else { return false }
            if case .none = result.action { return result.strip != nil }
            return true
        }
        view.table.action = #selector(clicked)
        view.table.onMenu = { [weak self] in self?.menu(for: $0) }
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        setUpDock()
    }

    func holdInPanel() {
        view.isHidden = false
        view.removeFromSuperview()
        view.translatesAutoresizingMaskIntoConstraints = true
        panel.contentView = view
    }

    // MARK: Opening and closing

    func open(over window: NSWindow, typing text: String = "") {
        home = window
        if chosenOn != .today() { day = .today() }
        guard !isDocked else {
            if dock.isFolded { unfold(focusing: false) }
            type(text)
            window.makeFirstResponder(view.field)
            view.field.currentEditor()?.selectedRange = NSRange(location: text.utf16.count, length: 0)
            return
        }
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
        onMove(position)
    }

    func close() {
        guard !isDocked else { return foldAway() }
        guard let window = parent else { return }
        let hadKeyboard = panel.isKeyWindow
        parent = nil // First, because giving up the keyboard also calls this.
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResizeNotification, object: window)
        window.removeChildWindow(panel)
        panel.orderOut(nil)
        if hadKeyboard { window.makeKey() }
        rows = []
        view.table.reloadData() // The list may be drawn again in another place before it is next filled.
        onClose()
        onMove(position)
    }

    /// Under the title bar, in the middle, as wide as a line of a note.
    @objc private func place() {
        guard let parent else { return }
        let room = parent.convertToScreen(parent.contentLayoutRect)
        let size = NSSize(width: min(720, room.width - 32), height: (room.height * 0.7).rounded())
        panel.setFrame(NSRect(x: (room.midX - size.width / 2).rounded(), y: room.maxY - size.height, width: size.width, height: size.height), display: true)
        view.table.sizeLastColumnToFit()
    }

    func windowDidResignKey(_ notification: Notification) { if !isDocked { close() } }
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
        guard isOpen else { return }
        // Notes save often, so what is being looked at must not move.
        let clip = view.table.enclosingScrollView?.contentView, place = clip?.bounds.origin
        show(keeping: view.table.selectedRow)
        if let clip, let place, isDocked {
            view.layoutSubtreeIfNeeded()
            clip.scroll(to: clip.constrainBoundsRect(NSRect(origin: place, size: clip.bounds.size)).origin)
        }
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
        let empty = !rows.isEmpty ? nil : isOnSlab ? slab.empty : "Nothing found"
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
