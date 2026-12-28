import AppKit

/// Changing what is planned, and dragging it.
extension PlannerController {
    // MARK: Changing

    func open(_ item: PlanItem) { host?.open(item) }

    func cycle(_ item: PlanItem) {
        guard let task = item.task else { return }
        pending = PlanItemView.key(item, item.day)
        host?.change(task, .mark(task.task.state.next, stamp: .today()))
    }

    func retime(_ item: PlanItem, _ time: TimeRange) {
        guard time != item.time else { return }
        pending = PlanItemView.key(item, item.day)
        if host?.retime(item, time) != true { pending = nil }
    }

    func move(_ item: PlanItem, _ drop: PlanDrop) {
        // Off this page, there is nothing to give the keyboard to.
        let isAway = mode == .day && drop.day != day
        pending = isAway ? nil : mode == .month ? MonthCell.key(drop.day) : PlanItemView.key(item, drop.day)
        guard host?.move(item, drop) == true else { return pending = nil }
        if isAway { bar.say("Moved to \(drop.day.plainName(from: .today()))") }
    }

    /// For the right mouse button.
    func menu(for item: PlanItem) -> NSMenu {
        let menu = NSMenu()
        menu.allowsContextMenuPlugIns = false
        func add(_ title: String, _ run: @escaping () -> Void) { menu.addItem(PlannerMenuItem(title, run)) }
        add("Open in Note") { [weak self] in self?.open(item) }
        menu.addItem(.separator())
        for state in [TaskState.open, .inProgress, .done, .cancelled] {
            guard let task = item.task else { break }
            add(state.name) { [weak self] in self?.host?.change(task, .mark(state.mark, stamp: .today())) }
            menu.items.last?.state = task.task.state == state ? .on : .off
        }
        if item.task != nil { menu.addItem(.separator()) }
        let today = Day.today()
        for to in Set([today, today + 1, item.day + 1, item.day + 7]).sorted() where to != item.day {
            add("Move to \(to.plainName(from: today))") { [weak self] in self?.move(item, PlanDrop(day: to)) }
        }
        if item.isOwn, item.time != nil { add("Take Off the Schedule") { [weak self] in self?.move(item, PlanDrop(day: item.day, time: .none)) } }
        return menu
    }

    // MARK: Following the mouse

    /// Follows the mouse until it is let go. Gives where that was, or nil if Escape was pressed.
    func follow(_ moved: (NSEvent) -> Void) -> NSPoint? {
        guard let window = view.window else { return nil }
        isHeld = true
        defer { release() }
        var last: NSEvent?
        while true {
            let event = window.nextEvent(matching: [.leftMouseDragged, .leftMouseUp, .keyDown], until: Date(timeIntervalSinceNow: 0.05), inMode: .eventTracking, dequeue: true)
            switch event?.type {
            case .leftMouseUp: return event?.locationInWindow
            case .keyDown: if event?.charactersIgnoringModifiers == "\u{1B}" { return nil }
            case .leftMouseDragged:
                last = event
                event.map(moved)
            default:
                // Let go where this could not be told of it.
                if NSEvent.pressedMouseButtons & 1 == 0 { return nil }
                if let last, page?.autoscroll(with: last) == true { moved(last) }
                turnPage()
            }
        }
    }

    /// A press on an item: dragging moves it, and a click opens it unless it is for something else.
    func drag(_ item: PlanItem, from start: NSEvent, grip: CGFloat = 0, click: (() -> Void)? = nil) {
        let from = start.locationInWindow
        var isDragging = false
        let end = follow { event in
            let point = event.locationInWindow
            if !isDragging, hypot(point.x - from.x, point.y - from.y) < 4 { return }
            isDragging = true
            carry(item, to: point, grip: grip)
        }
        if let end, isDragging { drop(item, at: end, grip: grip) } else if end != nil { click?() ?? open(item) }
        endCarry()
    }

    private func place(_ item: PlanItem, _ point: NSPoint, _ grip: CGFloat) -> PlanDrop? {
        guard let page, scroll.frame.contains(view.convert(point, from: nil)) else { return nil }
        return page.drop(item, at: page.convert(point, from: nil), grip: grip)
    }

    /// Shows what is dragged, and where it would go. `point` is in the window.
    func carry(_ item: PlanItem, to point: NSPoint, grip: CGFloat = 0) {
        NSCursor.closedHand.set()
        carried.show(item.title, at: view.convert(point, from: nil), in: view)
        page?.mark(place(item, point, grip), item)
        let over = bar.convert(point, from: nil)
        let step = bar.previous.frame.contains(over) ? -1 : bar.next.frame.contains(over) ? 1 : 0
        if step == 0 { turn = nil } else if turn?.step != step { turn = (step, Date() + 0.6) }
    }

    /// Goes on to the next page while something is held over its button.
    func turnPage(_ now: Date = Date()) {
        guard let turn, now >= turn.at else { return }
        step(turn.step)
        self.turn = (turn.step, now + 0.9)
    }

    func drop(_ item: PlanItem, at point: NSPoint, grip: CGFloat = 0) {
        let drop = place(item, point, grip)
        endCarry()
        if let drop { move(item, drop) }
    }

    private func endCarry() {
        turn = nil
        carried.removeFromSuperview()
        page?.unmark()
    }
}

private final class PlannerMenuItem: NSMenuItem {
    private let run: () -> Void
    init(_ title: String, _ run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(chosen), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError() }
    @objc private func chosen() { run() }
}

/// The name of what is being dragged, beside the pointer.
final class PlannerCarried: NSView {
    private var words = NSAttributedString()
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ title: String, at point: NSPoint, in view: NSView) {
        words = PlannerLook.text(title, PlannerLook.font(12, .medium), Theme.current.color(.onFill))
        frame = NSRect(x: point.x + 10, y: point.y + 6, width: min(220, words.size().width + 17), height: 22)
        if superview !== view { view.addSubview(self) }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        Theme.current.color(.fill).withAlphaComponent(0.92).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4).fill()
        words.draw(in: bounds.insetBy(dx: 8, dy: 3))
    }
}
