import AppKit

/// The top of a database: its views, what it shows, and how many notes that is.
final class DatabaseBar: NSView {
    private static let row: CGFloat = 42
    private unowned let owner: DatabaseController
    let filter, sort, group, columns, layoutButton, add: PlannerButton
    /// For one in a note: to open it in a tab, and to show how it is written.
    private var extras: [PlannerButton] = []
    private(set) var views: [PlannerButton] = []
    private var names: [String] = []
    private(set) var note = ""
    private var said: String?
    private var problem: String?
    private var choices: [PlannerButton] { [filter, sort, group, columns, layoutButton] }

    init(_ owner: DatabaseController) {
        self.owner = owner
        func menu(_ key: String, _ title: String, _ symbol: String, _ tip: String, _ make: @escaping (DatabaseController) -> NSMenu) -> PlannerButton {
            PlannerButton(key, title, symbol: symbol, tip: tip) { [weak owner] in
                guard let owner, let button = owner.bar.button(key) else { return }
                owner.closePanel()
                make(owner).popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 2), in: button)
            }
        }
        filter = PlannerButton("filter", "Filter", symbol: "line.3.horizontal.decrease", tip: "Choose which notes show") { [weak owner] in owner?.togglePanel(.filter) }
        sort = PlannerButton("sort", "Sort", symbol: "arrow.up.arrow.down", tip: "Choose their order") { [weak owner] in owner?.togglePanel(.sort) }
        group = menu("group", "Group", "square.stack", "Put them in groups") { $0.groupMenu() }
        columns = menu("columns", "Columns", "rectangle.split.3x1", "Choose the properties to show") { $0.columnsMenu() }
        layoutButton = menu("layout", "Layout", "tablecells", "Table or Kanban, lines in a cell, and how many notes show") { $0.layoutMenu() }
        add = PlannerButton("new", "New", symbol: "plus", .prominent, tip: "New note here (⌘N)") { [weak owner] in owner?.newNote() }
        super.init(frame: .zero)
        for button in choices + [add] { addSubview(button) }
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    var height: CGFloat { Self.row + (problem == nil ? 0 : 28) }

    func button(_ key: String) -> PlannerButton? { (views + choices + extras + [add]).first { $0.key == key } }

    func add(_ buttons: [PlannerButton]) {
        extras = buttons
        for button in buttons { addSubview(button, positioned: .below, relativeTo: add) }
    }

    /// Matches the view that shows.
    func show() {
        let view = owner.current, all = owner.database.views.map(\.name)
        if all != names {
            for button in views { button.removeFromSuperview() }
            names = all
            views = all.count < 2 ? [] : all.enumerated().map { n, name in PlannerButton("view:\(n)", name, tip: "Show “\(name)”") { [weak owner] in owner?.choose(view: n) } }
            for button in views { addSubview(button, positioned: .below, relativeTo: filter) }
        }
        for (n, button) in views.enumerated() { button.isOn = n == owner.chosen }
        filter.isOn = !view.tests.list.isEmpty
        sort.isOn = !view.sorts.isEmpty
        group.isOn = view.group != nil
        layoutButton.symbol = owner.isBoard ? "rectangle.3.group" : "tablecells"
        let total = owner.result?.total ?? 0, shown = min(total, view.limit ?? total)
        note = owner.isUnread ? "" : shown < total ? "\(shown) of \(total) notes" : total == 1 ? "1 note" : "\(total) notes"
        said = nil
        if problem != owner.problem {
            problem = owner.problem
            superview?.needsLayout = true
        }
        needsLayout = true
        needsDisplay = true
    }

    /// Says what just happened, in place of the count.
    func say(_ text: String) {
        said = text
        needsDisplay = true
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }

    private func name(_ isShort: Bool) {
        let view = owner.current, titles = ["Filter" + (view.tests.list.isEmpty ? "" : " \(view.tests.list.count)"), "Sort" + (view.sorts.count > 1 ? " \(view.sorts.count)" : ""), "Group", owner.isBoard ? "Fields" : "Columns", owner.isBoard ? "Kanban" : "Table"]
        for (button, title) in zip(choices, titles) {
            button.title = isShort ? "" : title
            button.setAccessibilityLabel(title)
        }
    }

    override func layout() {
        super.layout()
        let height: CGFloat = 26, y = (Self.row - height) / 2
        name(false)
        let wide = (views + choices + extras).reduce(0) { $0 + $1.width + 5 } + add.width + 110
        if wide > bounds.width { name(true) }
        var x: CGFloat = 10
        for (n, button) in (views + choices).enumerated() {
            if n == views.count, n > 0 { x += 8 }
            button.frame = NSRect(x: x, y: y, width: button.width, height: height)
            button.needsDisplay = true
            x += button.width + 5
        }
        add.frame = NSRect(x: max(x, bounds.width - 10 - add.width), y: y, width: add.width, height: height)
        x = add.frame.minX
        for button in extras.reversed() {
            x -= button.width + 5
            button.frame = NSRect(x: x, y: y, width: button.width, height: height)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current
        theme.color(.background).setFill()
        bounds.fill()
        let left = layoutButton.frame.maxX + 12, right = (extras.first ?? add).frame.minX, room = right - left - 10
        if room > 30 {
            let words = PlannerLook.text(said ?? note, PlannerLook.font(12), theme.color(said == nil ? .secondary : .accent)), width = min(room, words.size().width + 1)
            words.draw(in: NSRect(x: right - 10 - width, y: 13, width: width, height: 17))
        }
        if let problem {
            theme.blend(.accent, 0.14, into: .background).setFill()
            NSRect(x: 0, y: Self.row, width: bounds.width, height: 28).fill()
            PlannerLook.draw(symbol: "exclamationmark.triangle", in: NSRect(x: 12, y: Self.row, width: 14, height: 28), size: 11, theme.color(.text))
            PlannerLook.text(problem, PlannerLook.font(12), theme.color(.text)).draw(in: NSRect(x: 34, y: Self.row + 6, width: bounds.width - 44, height: 17))
        }
        theme.color(.line).setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }
}
