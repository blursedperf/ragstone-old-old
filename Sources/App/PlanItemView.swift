import AppKit

/// A task or time block in the planner. Its box moves it on a state, a click opens it, and it can be dragged.
final class PlanItemView: NSView, PlannerPart, PlannerStop {
    enum Look {
        /// In a list of tasks, in a column of the week, or on the hours.
        case row, week, hours
    }

    let item: PlanItem
    let look: Look
    let key: String
    private unowned let planner: PlannerController
    /// What is under its title: its times, or the note it is from.
    var detail: String { didSet { needsDisplay = true } }
    private static let boxSize: CGFloat = 16
    /// How near its top or bottom edge a press resizes it.
    private static let edge: CGFloat = 5

    init(_ item: PlanItem, _ look: Look, _ planner: PlannerController, detail: String = "") {
        (self.item, self.look, self.planner, self.detail) = (item, look, planner, detail)
        key = Self.key(item, item.day)
        super.init(frame: .zero)
        toolTip = item.title
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel([item.time?.text, item.title, detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "))
        if let state = item.task?.task.state {
            setAccessibilityValue(state.name)
            setAccessibilityCustomActions([NSAccessibilityCustomAction(name: "Next state") { [weak self] in self?.cycle(); return true }])
        }
    }

    required init?(coder: NSCoder) { nil }

    static func key(_ item: PlanItem, _ day: Day) -> String { "item:\(day.text):\(item.title)" }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }
    override func accessibilityPerformPress() -> Bool { planner.open(item); return true }

    // MARK: Drawing

    private var isBlock: Bool { item.time != nil }
    private var pad: CGFloat { look == .row ? 4 : isBlock ? 7 : 4 }
    private var textX: CGFloat { pad + (item.task == nil ? 2 : Self.boxSize + 5) }
    /// Too low for two lines.
    private var isShort: Bool { look == .hours && bounds.height < 34 }

    private var title: NSAttributedString {
        let color: ThemeColor = item.isClosed ? .secondary : .text
        return PlannerLook.text(item.title, PlannerLook.font(12, look == .hours ? .semibold : .regular), Theme.current.color(color), struck: item.isClosed, wraps: look != .hours)
    }

    private var lowerText: NSAttributedString {
        PlannerLook.text(look == .week ? item.time?.text.prefix(5).description ?? "" : detail, PlannerLook.font(11), Theme.current.color(isBlock && !item.isClosed ? .accent : .secondary))
    }

    private func titleHeight(_ width: CGFloat) -> CGFloat {
        title.boundingRect(with: NSSize(width: max(20, width - textX - pad), height: 400), options: .usesLineFragmentOrigin).height.rounded(.up)
    }

    func fit(_ width: CGFloat) -> CGFloat { titleHeight(width) + (lowerText.length == 0 ? 0 : 15) + (look == .row ? 6 : 8) }

    private var box: NSRect? {
        guard item.task != nil else { return nil }
        return NSRect(x: pad, y: isShort ? (bounds.height - Self.boxSize) / 2 : look == .row ? 3 : 4, width: Self.boxSize, height: Self.boxSize)
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current, width = max(0, bounds.width - textX - pad)
        if isBlock {
            let shape = NSBezierPath(roundedRect: bounds, xRadius: 3, yRadius: 3)
            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            (item.isClosed ? theme.blend(.secondary, 0.08, into: .background) : theme.blend(.accent, 0.13, into: .background)).setFill()
            bounds.fill()
            theme.color(item.isClosed ? .faint : .accent).setFill()
            NSRect(x: 0, y: 0, width: 3, height: bounds.height).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        if let box, let state = item.task?.task.state { PlannerLook.draw(symbol: state.icon, in: box, size: 13, theme.color(state.isClosed ? .secondary : .accent)) }
        if isShort {
            let time = PlannerLook.text(item.time.map { String($0.text.prefix(5)) } ?? "", PlannerLook.font(11), theme.color(item.isClosed ? .secondary : .accent)), y = (bounds.height - 15) / 2
            time.draw(at: NSPoint(x: textX, y: y))
            title.draw(in: NSRect(x: textX + 36, y: y, width: max(0, width - 36), height: 15))
        } else if look == .week, isBlock {
            lowerText.draw(at: NSPoint(x: textX, y: 4))
            title.draw(with: NSRect(x: textX, y: 19, width: width, height: bounds.height - 19), options: .usesLineFragmentOrigin)
        } else {
            let height = look == .hours ? 15 : titleHeight(bounds.width), top: CGFloat = look == .row ? 3 : 4
            title.draw(with: NSRect(x: textX, y: top, width: width, height: height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
            lowerText.draw(in: NSRect(x: textX, y: top + height, width: width, height: 15))
        }
        PlannerLook.ring(self)
    }

    // MARK: Mouse

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { false }
    override var mouseDownCanMoveWindow: Bool { false }

    override func resetCursorRects() {
        guard look == .hours, item.isOwn else { return }
        addCursorRect(NSRect(x: 0, y: 0, width: bounds.width, height: Self.edge), cursor: .resizeUpDown)
        addCursorRect(NSRect(x: 0, y: bounds.height - Self.edge, width: bounds.width, height: Self.edge), cursor: .resizeUpDown)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        window?.makeFirstResponder(self)
        if box?.insetBy(dx: -2, dy: -2).contains(point) == true { return cycle() }
        if look == .hours, item.isOwn, let hours = superview as? HoursView, point.y < Self.edge || point.y > bounds.height - Self.edge {
            return hours.resize(self, fromTop: point.y < Self.edge)
        }
        planner.drag(item, from: event, grip: look == .hours ? point.y : 0)
    }

    override func menu(for event: NSEvent) -> NSMenu? { planner.menu(for: item) }

    // MARK: Keyboard

    func cycle() { planner.cycle(item) }

    override func keyDown(with event: NSEvent) {
        if !planner.key(event, on: self) { nextResponder?.keyDown(with: event) }
    }
}

extension TaskState {
    var name: String { switch self { case .open: "To do"; case .inProgress: "In progress"; case .done: "Done"; case .cancelled: "Cancelled" } }

    var mark: Character { switch self { case .open: " "; case .inProgress: "/"; case .done: "x"; case .cancelled: "-" } }

    /// The next one when its box is clicked in the planner.
    var next: Character { switch self { case .open: "x"; case .done: "/"; case .inProgress: "-"; case .cancelled: " " } }
}
