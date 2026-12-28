import AppKit

/// The top of the planner: which day or week it is on, and how it is shown.
final class PlannerBar: NSView {
    static let height: CGFloat = 42
    let previous, today, next, open: PlannerButton
    let modes: [PlannerButton]
    private var title = "", note = ""
    private var buttons: [PlannerButton] { [previous, today, next] + modes + [open] }

    init(_ planner: PlannerController) {
        previous = PlannerButton("previous", "", symbol: "chevron.left", tip: "Previous (←)") { [weak planner] in planner?.step(-1) }
        today = PlannerButton("today", "Today", tip: "Go to today (T)") { [weak planner] in planner?.goToToday() }
        next = PlannerButton("next", "", symbol: "chevron.right", tip: "Next (→)") { [weak planner] in planner?.step(1) }
        modes = PlannerController.Mode.allCases.map { mode in
            PlannerButton("mode:" + mode.rawValue, mode.title, tip: "Show the \(mode.rawValue) (\(mode.title.prefix(1)))") { [weak planner] in planner?.show(mode) }
        }
        open = PlannerButton("open", "Open Note", symbol: "doc.text", .prominent) { [weak planner] in planner.map { $0.host?.open($0.day) } }
        super.init(frame: .zero)
        for button in buttons { addSubview(button) }
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    func show(_ title: String, _ note: String, mode: PlannerController.Mode, hasNote: Bool) {
        (self.title, self.note) = (title, note)
        for (button, each) in zip(modes, PlannerController.Mode.allCases) { button.isOn = each == mode }
        open.title = hasNote ? "Open Note" : "Create Note"
        open.setAccessibilityLabel(open.title)
        needsLayout = true
        for button in buttons { button.needsDisplay = true }
        needsDisplay = true
    }

    /// Says what just happened, in place of what is beside the title.
    func say(_ text: String) {
        note = text
        needsDisplay = true
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }

    override func layout() {
        super.layout()
        let height: CGFloat = 26, y = (Self.height - height) / 2
        var x: CGFloat = 10
        for button in [previous, today, next] {
            button.frame = NSRect(x: x, y: y, width: button.width, height: height)
            x += button.width + 5
        }
        x = bounds.width - 10 - open.width
        open.frame = NSRect(x: x, y: y, width: open.width, height: height)
        x -= 5
        for button in modes.reversed() {
            x -= button.width
            button.frame = NSRect(x: x, y: y, width: button.width, height: height)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current, left = next.frame.maxX + 10, room = (modes.first?.frame.minX ?? 0) - left - 10
        guard room > 30 else { return }
        let words = PlannerLook.text(title, PlannerLook.font(13, .semibold), theme.color(.heading)), width = min(room, words.size().width + 1)
        words.draw(in: NSRect(x: left, y: 13, width: width, height: 17))
        let more = PlannerLook.text(note, PlannerLook.font(11, .medium), theme.color(.accent))
        if room - width > more.size().width + 12 { more.draw(at: NSPoint(x: left + width + 10, y: 14)) }
    }
}
