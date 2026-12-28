import AppKit

/// A day's hours, with its time blocks. Drag down them to draw a new block.
final class HoursView: NSView, PlannerPart, PlannerStop {
    static let hourHeight: CGFloat = 46
    private static let gutter: CGFloat = 46, margin: CGFloat = 8
    let key = "hours"
    let hours: PlanHours
    let blocks: [PlanItemView]
    private let columns: [(column: Int, of: Int)]
    private unowned let planner: PlannerController
    private let over = HoursOverlay()

    init(_ blocks: [PlanItemView], _ planner: PlannerController) {
        (self.blocks, self.planner, hours) = (blocks, planner, planner.hours)
        columns = PlanHours.columns(blocks.map { $0.item.time ?? TimeRange(0) })
        super.init(frame: .zero)
        for view in blocks { addSubview(view) }
        over.view = self
        addSubview(over)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Hours")
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    // MARK: Places

    /// The hour the arrows are on.
    private var hour: Int { min(max(planner.hour, hours.first), hours.last - 1) }
    var place: NSRect { row(hour) }

    private func row(_ hour: Int) -> NSRect {
        NSRect(x: Self.gutter, y: Self.margin + CGFloat(hour - hours.first) * Self.hourHeight, width: bounds.width - Self.gutter, height: Self.hourHeight)
    }

    /// 0 at the top of the first hour and 1 at the end of the last.
    func height(at point: NSPoint) -> Double { (point.y - Self.margin) / (CGFloat(hours.count) * Self.hourHeight) }

    func frame(_ time: TimeRange, column: Int = 0, of count: Int = 1) -> NSRect {
        let all = CGFloat(hours.count) * Self.hourHeight, width = (bounds.width - Self.gutter) / CGFloat(count)
        let top = hours.height(time.start) * all
        // The shortest can still be read.
        return NSRect(x: Self.gutter + CGFloat(column) * width, y: Self.margin + top, width: width - 3, height: max(20, hours.height(time.end) * all - top) - 2)
    }

    func fit(_ width: CGFloat) -> CGFloat {
        let height = CGFloat(hours.count) * Self.hourHeight + 2 * Self.margin
        setFrameSize(NSSize(width: width, height: height))
        for (view, spot) in zip(blocks, columns) { if let time = view.item.time { view.frame = frame(time, column: spot.column, of: spot.of) } }
        over.frame = bounds
        return height
    }

    /// Where something being drawn or dragged would go.
    var mark: TimeRange? { didSet { if mark != oldValue { over.needsDisplay = true } } }
    func updateNow() { needsDisplay = true; over.needsDisplay = true }

    /// Now, in minutes, if it is on these hours today.
    fileprivate var now: Int? {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: Date()), now = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return planner.day == .today() && (hours.start...hours.end).contains(now) ? now : nil
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current
        if planner.isPicked, planner.draft.start / 60 >= hours.first, planner.draft.start / 60 < hours.last {
            theme.blend(.accent, 0.08, into: .background).setFill()
            row(planner.draft.start / 60).fill()
        }
        for hour in hours.first...hours.last {
            let y = Self.margin + CGFloat(hour - hours.first) * Self.hourHeight
            theme.color(.hairline).setFill()
            NSRect(x: Self.gutter, y: y, width: bounds.width - Self.gutter, height: 1).fill()
            guard hour < hours.last, now.map({ abs($0 - hour * 60) >= 15 }) ?? true else { continue }
            let label = PlannerLook.text(String(format: "%02d:00", hour), PlannerLook.font(11), theme.color(.secondary))
            label.draw(at: NSPoint(x: Self.gutter - label.size().width - 8, y: y - 7))
        }
        if window?.firstResponder === self {
            let ring = NSBezierPath(roundedRect: row(hour).insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4)
            ring.lineWidth = 2
            theme.color(.accent).setStroke()
            ring.stroke()
        }
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        let start = convert(event.locationInWindow, from: nil)
        window?.makeFirstResponder(self)
        guard start.x >= Self.gutter else { return }
        var range: TimeRange?
        let end = planner.follow { event in
            let now = self.convert(event.locationInWindow, from: nil)
            guard range != nil || abs(now.y - start.y) >= 5 else { return }
            range = self.hours.drawn(self.height(at: start), self.height(at: now))
            self.mark = range
        }
        mark = nil
        guard end != nil else { return }
        planner.choose(range ?? TimeRange(Int(hours.drawn(height(at: start), height(at: start)).start / 60) * 60), isDrawn: range != nil)
    }

    /// Follows the mouse with one edge of a block.
    func resize(_ view: PlanItemView, fromTop: Bool) {
        guard let old = view.item.time else { return }
        var new = old
        let place = view.frame
        let end = planner.follow { event in
            let minute = self.hours.minute(self.height(at: self.convert(event.locationInWindow, from: nil)))
            new = fromTop ? TimeRange(min(minute, old.end - TimeRange.step), old.end) : TimeRange(old.start, max(minute, old.start + TimeRange.step))
            let frame = self.frame(new)
            view.frame = NSRect(x: place.minX, y: frame.minY, width: place.width, height: frame.height)
            view.detail = new.text + " · " + new.length
        }
        if end == nil || new == old {
            view.frame = place
            view.detail = old.text + " · " + old.length
        } else { planner.retime(view.item, new) }
    }

    // MARK: Keyboard

    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }

    override func keyDown(with event: NSEvent) {
        guard event.plainKey, let key = event.specialKey ?? (event.charactersIgnoringModifiers == " " ? .carriageReturn : nil) else { return nextResponder?.keyDown(with: event) ?? () }
        if let block = window?.firstResponder as? PlanItemView {
            // Back from a block to its hour.
            guard key == .leftArrow, let time = block.item.time else { return nextResponder?.keyDown(with: event) ?? () }
            planner.hour = time.start / 60
            window?.makeFirstResponder(self)
            return
        }
        switch key {
        case .upArrow where hour > hours.first: go(to: hour - 1)
        case .downArrow where hour < hours.last - 1: go(to: hour + 1)
        case .rightArrow:
            guard let first = blocks.first(where: { $0.item.time.map { $0.start < (hour + 1) * 60 && $0.end > hour * 60 } == true }) else { return nextResponder?.keyDown(with: event) ?? () }
            planner.focus(first)
        case .carriageReturn, .enter: planner.choose(TimeRange(hour * 60), isDrawn: false)
        default: nextResponder?.keyDown(with: event)
        }
    }

    private func go(to hour: Int) {
        planner.hour = hour
        needsDisplay = true
        scrollToVisible(place)
    }
}

/// What is drawn in front of the blocks: the time now, and where something would go.
private final class HoursOverlay: NSView {
    weak var view: HoursView?
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let view else { return }
        if let now = view.now {
            let y = view.frame(TimeRange(now)).minY, label = PlannerLook.text(TimeRange(now).text.prefix(5).description, PlannerLook.font(11, .semibold), .systemRed)
            NSColor.systemRed.setFill()
            label.draw(at: NSPoint(x: 38 - label.size().width, y: y - 7))
            NSBezierPath(ovalIn: NSRect(x: 43, y: y - 3, width: 6, height: 6)).fill()
            NSRect(x: 46, y: y - 0.75, width: bounds.width - 46, height: 1.5).fill()
        }
        guard let mark = view.mark else { return }
        let theme = Theme.current, box = view.frame(mark), shape = NSBezierPath(roundedRect: box.insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4)
        theme.color(.accent).withAlphaComponent(0.2).setFill()
        shape.fill()
        theme.color(.accent).setStroke()
        shape.lineWidth = 1.5
        shape.stroke()
        PlannerLook.text(mark.text, PlannerLook.font(11, .semibold), theme.color(.text)).draw(at: NSPoint(x: box.minX + 7, y: box.minY + 2))
    }
}

extension NSEvent {
    /// Whether no modifier is held with the key.
    var plainKey: Bool { modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty }
}
