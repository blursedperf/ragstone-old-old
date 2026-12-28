import AppKit

/// A database's table. It is drawn whole, for what is in view, and stays still while the space behind it scrolls: that
/// is how the headings and the first column stay in view.
final class GridView: NSView {
    /// The line the keyboard is on, or -1 for the headings.
    struct Place: Equatable { var line = 0, column = 0 }

    unowned let owner: DatabaseController
    let scroll = InnerScrollView(), space = GridSpace()
    var grid: GridLayout?
    var place = Place() { didSet { if place != oldValue { announce() }; needsDisplay = true } }
    /// The column being made wider, or carried to a new place.
    var sizing: (id: String, width: CGFloat)?
    var carrying: (column: Int, before: Int)?
    let box = GridBox()
    /// Where something is being typed.
    var typing: Place?

    init(_ owner: DatabaseController) {
        self.owner = owner
        super.init(frame: .zero)
        clipsToBounds = true
        scroll.documentView = space
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        scroll.automaticallyAdjustsContentInsets = false
        scroll.drawsBackground = false
        space.addSubview(self)
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        setUpTyping()
        setAccessibilityElement(true)
        setAccessibilityRole(.table)
        setAccessibilityLabel("Notes in this database")
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { owner.closePanel(); needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }

    var hasKeyboard: Bool { window?.firstResponder === self || window?.firstResponder === box.editor }
    var origin: NSPoint { scroll.contentView.bounds.origin }

    // MARK: What is shown

    /// Keeps to the same note and column, wherever they are now.
    func show(_ new: GridLayout) {
        let old = grid, was = place
        grid = new
        if let old, !new.columns.isEmpty {
            let id = old.columns.indices.contains(was.column) ? old.columns[was.column] : ""
            var now = Place(line: min(was.line, new.lines.count - 1), column: new.columns.firstIndex(of: id) ?? min(was.column, new.columns.count - 1))
            if let path = old.row(was.line)?.path { now.line = new.line(of: path, in: old.group(was.line)?.key) ?? now.line } else if old.isGroup(was.line), let key = old.group(was.line)?.key {
                now.line = new.lines.indices.first { new.isGroup($0) && new.group($0)?.key == key } ?? now.line
            }
            place = now
        } else { place = Place(line: new.lines.isEmpty ? -1 : 0) }
        fit()
    }

    func fit() {
        guard let grid else { return }
        let room = scroll.contentSize
        space.setFrameSize(NSSize(width: max(room.width, grid.size.width), height: max(room.height, grid.size.height + 12)))
        scrolled()
    }

    @objc private func scrolled() {
        frame = scroll.contentView.bounds
        needsDisplay = true
        placeBox()
    }

    // MARK: Where things are

    /// Whether the first column stays in view.
    var isPinned: Bool { grid.map { !$0.columns.isEmpty && $0.width(0) < bounds.width / 2 } ?? false }

    func left(_ column: Int) -> CGFloat { column == 0 && isPinned ? max(0, -origin.x) : grid!.lefts[column] - origin.x }

    func frame(_ place: Place) -> NSRect {
        guard let grid, grid.columns.indices.contains(place.column) else { return .zero }
        let x = left(place.column), width = grid.width(place.column)
        if place.line < 0 { return NSRect(x: x, y: 0, width: width, height: GridLayout.heading) }
        guard grid.lines.indices.contains(place.line) else { return .zero }
        let y = GridLayout.heading + grid.tops[place.line] - origin.y, height = grid.height(place.line)
        return grid.isGroup(place.line) ? NSRect(x: 0, y: y, width: bounds.width, height: height) : NSRect(x: x, y: y, width: width, height: height)
    }

    func column(at x: CGFloat) -> Int? {
        guard let grid else { return nil }
        if isPinned, x >= left(0), x < left(0) + grid.width(0) { return 0 }
        return grid.column(at: x + origin.x)
    }

    func line(at y: CGFloat) -> Int? { y < GridLayout.heading ? -1 : grid?.line(at: y - GridLayout.heading + origin.y) }

    /// Scrolls just far enough to show it, clear of what stays in view.
    func reveal(_ place: Place) {
        guard let grid, grid.columns.indices.contains(place.column) else { return }
        var to = origin
        if grid.lines.indices.contains(place.line) {
            let top = grid.tops[place.line], bottom = grid.tops[place.line + 1] + GridLayout.heading
            // The first line brings the top of the table with it.
            to.y = place.line == 0 ? 0 : min(top, max(to.y, bottom - bounds.height + 2))
        }
        if !isPinned || place.column > 0, !grid.isGroup(place.line) {
            let pinned = isPinned ? grid.width(0) : 0
            to.x = min(grid.lefts[place.column] - pinned, max(to.x, grid.lefts[place.column + 1] - bounds.width))
        }
        to = NSPoint(x: max(0, min(to.x, space.frame.width - bounds.width)), y: max(0, min(to.y, space.frame.height - bounds.height)))
        guard to != origin else { return }
        scroll.contentView.scroll(to: to)
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let grid else { return }
        let theme = Theme.current
        theme.color(.background).setFill()
        bounds.fill()
        guard !grid.columns.isEmpty else { return }
        let pinned = isPinned ? left(0) + grid.width(0) : 0
        // The columns that scroll, then the one that does not over them, and the headings over them all.
        let body = NSRect(x: 0, y: GridLayout.heading, width: bounds.width, height: bounds.height - GridLayout.heading)
        let first = grid.line(at: origin.y) ?? 0, last = grid.line(at: origin.y + body.height) ?? grid.lines.count - 1
        let shown = first <= last ? first...last : nil
        let moving = grid.columns.indices.filter { (isPinned ? $0 > 0 : true) && left($0) < bounds.width && left($0) + grid.width($0) > pinned }
        clipped(NSRect(x: pinned, y: body.minY, width: bounds.width - pinned, height: body.height)) { drawCells(moving, shown, theme) }
        if isPinned { clipped(NSRect(x: 0, y: body.minY, width: pinned, height: body.height)) { drawCells([0], shown, theme) } }
        clipped(body) { drawGroups(shown, theme) }
        theme.color(.chrome).setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: GridLayout.heading).fill()
        clipped(NSRect(x: pinned, y: 0, width: bounds.width - pinned, height: GridLayout.heading)) { for n in moving { drawHeading(n, theme) } }
        if isPinned { drawHeading(0, theme) }
        theme.color(.line).setFill()
        NSRect(x: 0, y: GridLayout.heading - 1, width: bounds.width, height: 1).fill()
        if isPinned, origin.x > 0 { NSRect(x: pinned - 1, y: 0, width: 1, height: min(bounds.height, grid.size.height - origin.y)).fill() }
        if let carrying {
            theme.color(.accent).setFill()
            let x = carrying.before < grid.columns.count ? left(carrying.before) : left(grid.columns.count - 1) + grid.width(grid.columns.count - 1)
            NSRect(x: max(0, x - 1.5), y: 0, width: 3, height: bounds.height).fill()
        }
        if grid.lines.isEmpty {
            PlannerLook.text("No notes match.", PlannerLook.font(13), theme.color(.secondary)).draw(at: NSPoint(x: 12, y: GridLayout.heading + 14))
        }
        drawRing(theme)
    }

    private func clipped(_ box: NSRect, _ work: () -> Void) {
        NSGraphicsContext.saveGraphicsState()
        box.clip()
        work()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawCells(_ columns: [Int], _ shown: ClosedRange<Int>?, _ theme: Theme) {
        guard let shown, let grid else { return }
        for line in shown {
            guard let row = grid.row(line) else { continue }
            for column in columns {
                let box = frame(Place(line: line, column: column))
                clipped(box) { grid.cell(row, column).draw(at: box.origin, theme) }
                theme.color(.hairline).setFill()
                NSRect(x: box.maxX - 1, y: box.minY, width: 1, height: box.height).fill()
                NSRect(x: box.minX, y: box.maxY - 1, width: box.width, height: 1).fill()
            }
        }
    }

    private func drawGroups(_ shown: ClosedRange<Int>?, _ theme: Theme) {
        guard let shown, let grid else { return }
        for line in shown where grid.isGroup(line) {
            let group = grid.group(line)!, box = frame(Place(line: line))
            theme.blend(.text, 0.05, into: .background).setFill()
            box.fill()
            PlannerLook.draw(symbol: owner.folded.contains(group.key) ? "chevron.right" : "chevron.down", in: NSRect(x: 8, y: box.minY, width: 12, height: box.height), size: 9, theme.color(.secondary))
            let name = PlannerLook.text(owner.name(of: group), PlannerLook.font(13, .semibold), theme.color(group.value.isEmpty ? .secondary : .heading))
            let count = PlannerLook.text(String(group.rows.count), PlannerLook.font(11), theme.color(.secondary)), wide = min(name.size().width + 1, bounds.width - 80)
            name.draw(in: NSRect(x: 26, y: box.minY + 7, width: wide, height: 18))
            count.draw(at: NSPoint(x: 26 + wide + 8, y: box.minY + 8))
            theme.color(.hairline).setFill()
            NSRect(x: 0, y: box.maxY - 1, width: bounds.width, height: 1).fill()
        }
    }

    private func drawHeading(_ column: Int, _ theme: Theme) {
        guard let grid else { return }
        let box = frame(Place(line: -1, column: column)), id = grid.columns[column], sorts = grid.view.sorts
        if carrying?.column == column { theme.blend(.accent, 0.2, into: .chrome).setFill(); box.fill() }
        var room = box.width - 2 * GridCell.pad.width
        if let at = sorts.firstIndex(where: { $0.property == id }) {
            room -= 18
            let x = box.maxX - 22
            PlannerLook.draw(symbol: sorts[at].isDown ? "arrow.down" : "arrow.up", in: NSRect(x: x, y: 0, width: 12, height: box.height - 1), size: 9, theme.color(.accent))
            if sorts.count > 1 { PlannerLook.text(String(at + 1), PlannerLook.font(9), theme.color(.accent)).draw(at: NSPoint(x: x + 12, y: 6)) }
        }
        PlannerLook.text(grid.titles[column], PlannerLook.font(12, .semibold), theme.color(.text)).draw(in: NSRect(x: box.minX + GridCell.pad.width, y: 7, width: max(0, room), height: 17))
        theme.color(.hairline).setFill()
        NSRect(x: box.maxX - 1, y: 5, width: 1, height: box.height - 11).fill()
    }

    private func drawRing(_ theme: Theme) {
        guard window?.firstResponder === self, typing == nil else { return }
        let box = frame(place)
        guard box.width > 0 else { return }
        clipped(place.line < 0 ? bounds : NSRect(x: 0, y: GridLayout.heading, width: bounds.width, height: bounds.height)) {
            let ring = NSBezierPath(roundedRect: box.insetBy(dx: 1, dy: 1), xRadius: 3, yRadius: 3)
            ring.lineWidth = 2
            theme.color(.accent).setStroke()
            ring.stroke()
        }
    }

    /// Tells VoiceOver what the keyboard is on.
    private func announce() {
        guard let grid, grid.columns.indices.contains(place.column) else { return }
        let title = grid.titles[place.column]
        let text = place.line < 0 ? title + ", heading" : grid.isGroup(place.line) ? owner.name(of: grid.group(place.line)!) + ", group" : grid.row(place.line).map {
            let value = GridCell.shown(grid.value($0, grid.columns[place.column]), grid.columns[place.column]).text
            return "\($0.name), \(title): \(value.isEmpty ? "empty" : value)"
        }
        setAccessibilityValue(text)
        if hasKeyboard { NSAccessibility.post(element: self, notification: .valueChanged) }
    }
}

/// What scrolls. It is as large as the whole table, with nothing in it but the part in view.
final class GridSpace: NSView {
    override var isFlipped: Bool { true }
    /// The table has to be drawn again for each step, not slid along.
    override class var isCompatibleWithResponsiveScrolling: Bool { false }
}
