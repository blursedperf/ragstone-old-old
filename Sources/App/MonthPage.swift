import AppKit

/// A month: six weeks of days, each with the first few things planned for it.
final class MonthPage: NSView, PlannerPage {
    private let cells: [MonthCell]
    private let names: [PlannerText]
    private unowned let planner: PlannerController

    init(_ days: [DaySummary], _ planner: PlannerController) {
        self.planner = planner
        cells = days.map { MonthCell($0, planner) }
        names = days.prefix(7).map { PlannerText($0.day.shortWeekday, size: 11, .semibold, .secondary) }
        super.init(frame: .zero)
        for view in names + cells as [NSView] { addSubview(view) }
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    func fit(_ width: CGFloat) -> CGFloat {
        let margin: CGFloat = 12, gap: CGFloat = 4, head: CGFloat = 20, all = min(width - 2 * margin, 1500), left = ((width - all) / 2).rounded()
        let each = ((all - 6 * gap) / 7).rounded(.down)
        // Fills the pane if it is high enough.
        let room = planner.scroll.contentSize.height - 2 * margin - head - 5 * gap, height = max(78, (room / 6).rounded(.down))
        for (n, name) in names.enumerated() { name.frame = NSRect(x: left + CGFloat(n) * (each + gap) + 7, y: margin - 4, width: each - 7, height: head) }
        for (n, cell) in cells.enumerated() {
            cell.frame = NSRect(x: left + CGFloat(n % 7) * (each + gap), y: margin + head + CGFloat(n / 7) * (height + gap), width: each, height: height)
        }
        return cells[41].frame.maxY + margin
    }

    func drop(_ item: PlanItem, at point: NSPoint, grip: CGFloat) -> PlanDrop? {
        cells.first { $0.frame.contains(point) && $0.day != item.day }.map { PlanDrop(day: $0.day) }
    }

    func mark(_ drop: PlanDrop?, _ item: PlanItem) { for cell in cells { cell.isTarget = cell.day == drop?.day } }
    func unmark() { for cell in cells { cell.isTarget = false } }
}

/// One day of the month. A click shows the day, and what is in it can be dragged to another.
final class MonthCell: NSView, PlannerStop {
    let summary: DaySummary
    let key: String
    private unowned let planner: PlannerController
    var isTarget = false { didSet { if isTarget != oldValue { needsDisplay = true } } }
    private static let head: CGFloat = 24, line: CGFloat = 16

    var day: Day { summary.day }
    /// Tab goes to the chosen day, and the arrows from there.
    var isTabStop: Bool { day == planner.day }
    private var items: [PlanItem] { summary.blocks + summary.tasks + summary.others }

    static func key(_ day: Day) -> String { "month:" + day.text }

    init(_ summary: DaySummary, _ planner: PlannerController) {
        (self.summary, self.planner, key) = (summary, planner, Self.key(summary.day))
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(([summary.day.fullName] + items.prefix(5).map(\.title)).joined(separator: ", "))
        toolTip = items.isEmpty ? nil : items.prefix(20).map { [$0.time?.text, $0.title].compactMap { $0 }.joined(separator: " ") }.joined(separator: "\n")
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }
    override func accessibilityPerformPress() -> Bool { planner.go(to: day, .day); return true }

    // MARK: Drawing

    /// Too narrow for words, so dots say what there is.
    private var isNarrow: Bool { bounds.width < 74 }
    private var noteMark: NSRect { NSRect(x: bounds.width - 22, y: 4, width: 18, height: 16) }

    /// What there is room to list. The last line says how many more there are.
    var listed: [PlanItem] {
        guard !isNarrow else { return [] }
        let lines = max(1, Int((bounds.height - Self.head - 4) / Self.line))
        return Array(items.prefix(items.count > lines ? lines - 1 : lines))
    }

    private func row(_ n: Int) -> NSRect { NSRect(x: 5, y: Self.head + CGFloat(n) * Self.line, width: bounds.width - 10, height: Self.line - 1) }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current, today = day == .today(), isInMonth = day.isInMonth(of: planner.day)
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        (isTarget ? theme.blend(.accent, 0.1, into: .background) : day.isWeekend ? theme.blend(.chrome, 0.25, into: .background) : theme.color(.background)).setFill()
        shape.fill()
        theme.color(isTarget || today ? .accent : isInMonth ? .line : .hairline).setStroke()
        shape.stroke()

        let number = PlannerLook.text("\(day.dayOfMonth)", PlannerLook.font(12, today || day == planner.day ? .bold : .medium), theme.color(today ? .onFill : isInMonth ? .text : .marks)), size = number.size()
        if today {
            theme.color(.fill).setFill()
            NSBezierPath(roundedRect: NSRect(x: 4, y: 4, width: size.width + 8, height: 17), xRadius: 4, yRadius: 4).fill()
        } else if day == planner.day {
            theme.color(.accent).setFill()
            NSRect(x: 8, y: 20, width: size.width, height: 1.5).fill()
        }
        number.draw(at: NSPoint(x: 8, y: 5))
        if summary.hasNote { PlannerLook.draw(symbol: "doc.text", in: noteMark, size: 10, theme.color(.secondary)) }
        if isNarrow {
            guard !items.isEmpty else { return PlannerLook.ring(self) }
            theme.color(items.contains { !$0.isClosed } ? .accent : .marks).setFill()
            NSBezierPath(ovalIn: NSRect(x: bounds.midX - 3, y: bounds.height - 14, width: 6, height: 6)).fill()
            return PlannerLook.ring(self)
        }
        if summary.total > 0 {
            let count = PlannerLook.text("\(summary.done)/\(summary.total)", PlannerLook.font(10), theme.color(.secondary)), width = count.size().width
            let x = bounds.width - width - (summary.hasNote ? 24 : 7)
            if x > size.width + 16 { count.draw(at: NSPoint(x: x, y: 6)) }
        }
        let listed = listed
        for (n, item) in listed.enumerated() { draw(item, in: row(n), theme) }
        if items.count > listed.count {
            PlannerLook.text("+\(items.count - listed.count) more", PlannerLook.font(10), theme.color(.secondary)).draw(in: row(listed.count).insetBy(dx: 3, dy: 0))
        }
        PlannerLook.ring(self)
    }

    private func draw(_ item: PlanItem, in box: NSRect, _ theme: Theme) {
        var x = box.minX + 3
        if let time = item.time {
            theme.blend(item.isClosed ? .secondary : .accent, item.isClosed ? 0.08 : 0.13, into: .background).setFill()
            NSBezierPath(roundedRect: box, xRadius: 2, yRadius: 2).fill()
            if box.width > 92 {
                PlannerLook.text(String(time.text.prefix(5)), PlannerLook.font(10), theme.color(item.isClosed ? .secondary : .accent)).draw(at: NSPoint(x: x, y: box.minY + 1))
                x += 33
            }
        }
        PlannerLook.text(item.title, PlannerLook.font(11), theme.color(item.isClosed ? .secondary : .text), struck: item.isClosed)
            .draw(in: NSRect(x: x, y: box.minY, width: box.maxX - x - 2, height: box.height))
    }

    // MARK: Mouse and keyboard

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil), day = day, planner = planner
        if summary.hasNote, noteMark.insetBy(dx: -3, dy: -3).contains(point) { return planner.host?.open(day) ?? () }
        let show = { planner.go(to: day, .day) }
        let n = Int((point.y - Self.head) / Self.line)
        guard point.y >= Self.head, listed.indices.contains(n) else { return show() }
        planner.drag(listed[n], from: event, click: show)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let point = convert(event.locationInWindow, from: nil), n = Int((point.y - Self.head) / Self.line)
        return point.y >= Self.head && listed.indices.contains(n) ? planner.menu(for: listed[n]) : nil
    }

    override func keyDown(with event: NSEvent) {
        if ["\r", "\u{3}"].contains(event.charactersIgnoringModifiers), event.modifierFlags.contains(.shift) { return planner.host?.open(day) ?? () }
        guard event.plainKey else { return nextResponder?.keyDown(with: event) ?? () }
        if [" ", "\r", "\u{3}"].contains(event.charactersIgnoringModifiers) { return planner.go(to: day, .day) }
        let step: Int
        switch event.specialKey {
        case .leftArrow: step = -1
        case .rightArrow: step = 1
        case .upArrow: step = -7
        case .downArrow: step = 7
        default: return nextResponder?.keyDown(with: event) ?? ()
        }
        // Up and down stop at the edges, to lead out of the month.
        guard abs(step) == 1 || planner.day.month(startingOn: PlannerSettings.firstWeekday).contains(day + step) else { return nextResponder?.keyDown(with: event) ?? () }
        planner.pending = Self.key(day + step)
        planner.go(to: day + step, .month)
    }
}
