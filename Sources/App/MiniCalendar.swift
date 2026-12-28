import AppKit

/// A small calendar beside a day, for going to another. It is one stop for the keyboard.
final class MiniCalendar: NSView, PlannerPart, PlannerStop {
    struct Month: Equatable {
        /// Six weeks.
        var days: [Day]
        /// Where the arrows are.
        var cursor: Day
        /// Days with a note, and with something still to do.
        var notes, busy: Set<Day>
    }

    let key = "calendar"
    private let month: Month
    private unowned let planner: PlannerController
    private static let head: CGFloat = 18, row: CGFloat = 28

    /// The calendar with its month above it.
    static func card(_ month: Month, _ planner: PlannerController) -> PlannerCard {
        let turn = { [weak planner] (step: Int) in planner?.look(at: month.cursor.firstOfMonth(after: step)) ?? () }
        let back = PlannerButton("calendar:previous", "", symbol: "chevron.left", .bare, tip: "Previous month") { turn(-1) }
        let next = PlannerButton("calendar:next", "", symbol: "chevron.right", .bare, tip: "Next month") { turn(1) }
        return PlannerCard([PlannerRow([(PlannerText(month.cursor.monthName, size: 13, .semibold, symbol: "calendar"), nil), (back, back.width), (next, next.width)]), MiniCalendar(month, planner)])
    }

    private init(_ month: Month, _ planner: PlannerController) {
        (self.month, self.planner) = (month, planner)
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Calendar, \(month.cursor.fullName)")
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }
    override func accessibilityPerformPress() -> Bool { planner.go(to: month.cursor, .day); return true }

    func fit(_ width: CGFloat) -> CGFloat { Self.head + 6 * Self.row }

    private func box(_ n: Int) -> NSRect {
        let width = bounds.width / 7
        return NSRect(x: CGFloat(n % 7) * width, y: Self.head + CGFloat(n / 7) * Self.row, width: width, height: Self.row)
    }

    var place: NSRect { month.days.firstIndex(of: month.cursor).map(box) ?? bounds }

    func day(at point: NSPoint) -> Day? { month.days.indices.first { box($0).contains(point) }.map { month.days[$0] } }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current, today = Day.today(), hasKeyboard = window?.firstResponder === self
        func write(_ text: String, _ font: NSFont, _ color: NSColor, in box: NSRect, y: CGFloat) {
            let words = PlannerLook.text(text, font, color)
            words.draw(at: NSPoint(x: box.midX - words.size().width / 2, y: box.minY + y))
        }
        for (n, day) in month.days.enumerated() {
            let box = box(n), isChosen = day == planner.day
            if n < 7 { write(String(day.shortWeekday.prefix(2)), PlannerLook.font(10), theme.color(.secondary), in: NSRect(x: box.minX, y: 0, width: box.width, height: Self.head), y: 1) }
            let chip = NSBezierPath(roundedRect: NSRect(x: box.midX - 15, y: box.minY + 1, width: 30, height: Self.row - 2), xRadius: 4, yRadius: 4)
            if isChosen {
                theme.color(.fill).setFill()
                chip.fill()
            }
            if hasKeyboard, day == month.cursor {
                theme.color(isChosen ? .text : .accent).setStroke()
                chip.lineWidth = 2
                chip.stroke()
            }
            let color: ThemeColor = isChosen ? .onFill : day == today ? .accent : day.isInMonth(of: month.cursor) ? .text : .marks
            write("\(day.dayOfMonth)", PlannerLook.font(12, isChosen || day == today ? .semibold : .regular), theme.color(color), in: box, y: 3)
            // A dot for a note, and a ring for something still to do, as on the Daily slab.
            let marks = [month.notes.contains(day), month.busy.contains(day)]
            var x = box.midX - CGFloat(marks.filter { $0 }.count * 6 - 2) / 2
            theme.color(isChosen ? .onFill : .secondary).set()
            for (isRing, isOn) in zip([false, true], marks) where isOn {
                let dot = NSBezierPath(ovalIn: NSRect(x: x, y: box.minY + 20, width: 4, height: 4).insetBy(dx: isRing ? 0.5 : 0, dy: isRing ? 0.5 : 0))
                if isRing { dot.stroke() } else { dot.fill() }
                x += 6
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        guard let day = day(at: convert(event.locationInWindow, from: nil)) else { return }
        // The first click of two has already gone to the day.
        if event.clickCount == 2 { planner.host?.open(planner.day) } else { planner.go(to: day, .day) }
    }

    override func keyDown(with event: NSEvent) {
        if ["\r", "\u{3}"].contains(event.charactersIgnoringModifiers), event.modifierFlags.contains(.shift) { return planner.host?.open(month.cursor) ?? () }
        guard event.plainKey else { return nextResponder?.keyDown(with: event) ?? () }
        if [" ", "\r", "\u{3}"].contains(event.charactersIgnoringModifiers) { return planner.go(to: month.cursor, .day) }
        let steps: [NSEvent.SpecialKey: Int] = [.leftArrow: -1, .rightArrow: 1, .upArrow: -7, .downArrow: 7]
        guard let step = event.specialKey.flatMap({ steps[$0] }), abs(step) == 1 || month.days.contains(month.cursor + step) else { return nextResponder?.keyDown(with: event) ?? () }
        planner.look(at: month.cursor + step)
    }
}
