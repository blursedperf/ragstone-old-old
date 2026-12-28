import AppKit

/// A week to choose a day from, shown as a row of the Drawbridge.
struct DayStrip {
    struct Item { var day: Day; var hasNote: Bool; var hasTasks: Bool }
    var items: [Item]
    var chosen: Day
    var today: Day
}

final class DayStripView: NSTableCellView {
    static let height: CGFloat = 64
    private static let edge: CGFloat = 14
    private let strip: DayStrip

    init(_ strip: DayStrip) {
        self.strip = strip
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel("Week, \(strip.chosen.fullName)")
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    /// Which day a click `x` along a row of this width is on.
    static func index(at x: CGFloat, width: CGFloat) -> Int { min(max(Int((x - edge) / ((width - 2 * edge) / 7)), 0), 6) }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current, width = (bounds.width - 2 * Self.edge) / 7
        for (n, item) in strip.items.enumerated() {
            let middle = Self.edge + (CGFloat(n) + 0.5) * width
            let isChosen = item.day == strip.chosen, isToday = item.day == strip.today
            func write(_ text: String, _ font: NSFont, _ color: NSColor, y: CGFloat) {
                let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
                string.draw(at: NSPoint(x: middle - string.size().width / 2, y: y))
            }
            write(item.day.shortWeekday, .systemFont(ofSize: 10, weight: isToday ? .semibold : .regular), theme.color(isToday ? .accent : .secondary), y: 5)
            if isChosen {
                theme.color(.accent).setFill()
                NSBezierPath(ovalIn: NSRect(x: middle - 14, y: 20, width: 28, height: 28)).fill()
            }
            write("\(item.day.dayOfMonth)", .systemFont(ofSize: 14, weight: isToday || isChosen ? .semibold : .regular),
                  isChosen ? theme.color(.background) : theme.color(isToday ? .accent : .text), y: 25)
            // A dot for a note, and a ring for tasks still to do.
            let marks = [item.hasNote, item.hasTasks]
            var x = middle - CGFloat(marks.filter { $0 }.count * 8 - 3) / 2
            for (isRing, isOn) in zip([false, true], marks) where isOn {
                let dot = NSBezierPath(ovalIn: NSRect(x: x, y: 53, width: 5, height: 5).insetBy(dx: isRing ? 0.5 : 0, dy: isRing ? 0.5 : 0))
                theme.color(.secondary).set()
                if isRing { dot.stroke() } else { dot.fill() }
                x += 8
            }
        }
    }
}
