import AppKit

/// A drop-down under one of a database's buttons, made of rows of buttons and fields.
class DatabasePanel: NSView {
    enum Kind: String { case filter, sort }
    /// A width of nil shares what room is left.
    typealias Row = [(view: NSView, width: CGFloat?)]

    let kind: Kind
    unowned let owner: DatabaseController
    private static let line: CGFloat = 26, gap: CGFloat = 6, pad: CGFloat = 10
    private(set) var rows: [Row] = []
    let shade = PanelShade()

    init(_ kind: Kind, _ owner: DatabaseController) {
        (self.kind, self.owner) = (kind, owner)
        super.init(frame: .zero)
        setAccessibilityElement(false)
        rebuild()
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    /// Clicks between the rows go no further.
    override func mouseDown(with event: NSEvent) {}

    // MARK: For each kind of panel

    func makeRows() -> [Row] { [] }
    /// The view was changed, perhaps by something else.
    func refresh() {}

    // MARK: Rows

    /// Makes the rows again. The keyboard stays where it was, or goes to `key`.
    func rebuild(focusing key: String? = nil) {
        let key = key ?? PlannerStops.focused(in: self)?.key
        for view in subviews { view.removeFromSuperview() }
        rows = makeRows()
        for row in rows { for (view, _) in row { addSubview(view) } }
        for case let field as PlannerField in PlannerStops.inside(self) { field.onLeave = { [weak self, weak field] command in field.flatMap { self?.owner.leave($0, command) } ?? false } }
        // Its size may well be the same, so it has to be told that what is in it is new.
        needsLayout = true
        superview?.needsLayout = true
        guard let key, window != nil else { return }
        layoutSubtreeIfNeeded()
        let stops = PlannerStops.inside(self)
        if let stop = stops.first(where: { $0.key == key }) ?? stops.last { window?.makeFirstResponder(stop) }
    }

    func size(room: CGFloat) -> NSSize {
        let width = min(room, 560)
        return NSSize(width: width, height: CGFloat(rows.count) * (Self.line + Self.gap) - Self.gap + 2 * Self.pad)
    }

    override func layout() {
        super.layout()
        var y = Self.pad
        for row in rows {
            let fixed = row.reduce(0) { $0 + ($1.width ?? 0) } + CGFloat(row.count - 1) * Self.gap, loose = row.filter { $0.width == nil }.count
            let share = loose == 0 ? 0 : max(30, (bounds.width - 2 * Self.pad - fixed) / CGFloat(loose))
            var x = Self.pad
            for (view, width) in row {
                view.frame = NSRect(x: x, y: y, width: width ?? share, height: Self.line)
                x += (width ?? share) + Self.gap
            }
            y += Self.line + Self.gap
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current, box = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        theme.color(.background).setFill()
        box.fill()
        theme.color(.line).setStroke()
        box.stroke()
    }

    // MARK: Parts

    /// A button that opens a list to choose from.
    func choice(_ key: String, _ title: String, label: String, _ menu: @escaping () -> NSMenu) -> PlannerButton {
        let button = PlannerButton(key, title, symbol: "chevron.up.chevron.down") { [weak self] in
            guard let self, let button = PlannerStops.inside(self).first(where: { $0.key == key }) else { return }
            menu().popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY + 2), in: button)
        }
        button.setAccessibilityLabel("\(label): \(title)")
        return button
    }

    func remove(_ key: String, _ label: String, _ run: @escaping () -> Void) -> PlannerButton { PlannerButton(key, "", symbol: "xmark", .bare, tip: label, run: run) }

    /// Every property, under what it belongs to.
    func propertyMenu(_ chosen: String, leaving out: Set<String> = [], extra: String? = nil, _ choose: @escaping (String) -> Void) -> NSMenu {
        let menu = NSMenu()
        for (title, test) in [("Properties", { Database.own($0) != nil }), ("Formulas", { $0.hasPrefix("formula.") }), ("The file", { $0.hasPrefix("file.") })] as [(String, (String) -> Bool)] {
            let ids = owner.properties.filter { test($0) && !out.contains($0) }
            guard !ids.isEmpty else { continue }
            menu.addItem(.sectionHeader(title: title))
            for id in ids { menu.addItem(WorkItem(owner.database.title(id), isOn: id == chosen) { choose(id) }) }
        }
        if let extra {
            menu.addItem(.separator())
            menu.addItem(WorkItem(extra, isOn: chosen.isEmpty) { choose("") })
        }
        return menu
    }
}

/// The shadow behind a drop-down. On the drop-down itself, the text in its fields would have one too.
final class PanelShade: NSView {
    init() {
        super.init(frame: .zero)
        shadow = NSShadow()
        shadow?.shadowBlurRadius = 12
        shadow?.shadowOffset = NSSize(width: 0, height: -3)
        shadow?.shadowColor = .black.withAlphaComponent(0.3)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        Theme.current.color(.background).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
    }
}

/// What a view is sorted by.
final class SortPanel: DatabasePanel {
    private var sorts: [DatabaseView.Sort] { owner.current.sorts }
    private var shown: [DatabaseView.Sort] = []

    init(_ owner: DatabaseController) { super.init(.sort, owner) }
    required init?(coder: NSCoder) { nil }

    override func refresh() { if sorts != shown { rebuild() } }

    private func change(focusing key: String? = nil, _ work: @escaping (inout [DatabaseView.Sort]) -> Void) {
        owner.changeView { work(&$0.sorts) }
        rebuild(focusing: key)
    }

    override func makeRows() -> [Row] {
        shown = sorts
        var rows: [Row] = sorts.enumerated().map { n, sort in
            let words = SortWords(owner.testKind(sort.property)), used = Set(sorts.map(\.property)).subtracting([sort.property])
            let property = choice("property:\(n)", owner.database.title(sort.property), label: "Sort by") { [unowned self] in
                propertyMenu(sort.property, leaving: used) { id in self.change { $0[n].property = id } }
            }
            let way = choice("way:\(n)", (sort.isDown ? words.down : words.up).capitalizedFirst, label: "Order") { [unowned self] in
                let menu = NSMenu()
                for isDown in [false, true] { menu.addItem(WorkItem((isDown ? words.down : words.up).capitalizedFirst, isOn: sort.isDown == isDown) { self.change { $0[n].isDown = isDown } }) }
                return menu
            }
            let up = PlannerButton("up:\(n)", "", symbol: "arrow.up", .bare, tip: "Earlier") { [unowned self] in if n > 0 { change(focusing: "up:\(n - 1)") { $0.swapAt(n, n - 1) } } }
            let down = PlannerButton("down:\(n)", "", symbol: "arrow.down", .bare, tip: "Later") { [unowned self] in if n + 1 < sorts.count { change(focusing: "down:\(n + 1)") { $0.swapAt(n, n + 1) } } }
            let cross = remove("remove:\(n)", "Remove this sort") { [unowned self] in change(focusing: "remove:\(max(0, n - 1))") { $0.remove(at: n) } }
            return [(PlannerText(n == 0 ? "Sort by" : "then by"), 54), (property, nil), (way, nil), (up, 26), (down, 26), (cross, 26)]
        }
        let used = Set(sorts.map(\.property))
        rows.append([(choice("add", sorts.isEmpty ? "Sort by…" : "Then by…", label: "Add a sort") { [unowned self] in
            propertyMenu("-", leaving: used) { id in self.change(focusing: "property:\(used.count)") { $0.append(.init(property: id)) } }
        }, 120)])
        return rows
    }
}
