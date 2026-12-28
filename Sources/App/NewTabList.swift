import AppKit

/// What a new tab offers to open or make. The arrows and Return work it, as well as the mouse.
final class NewTabList: NSView, PointerView {
    private static let rowHeight: CGFloat = 34, width: CGFloat = 320
    /// The commands, each with a picture and what to call it here.
    private static let choices: [(id: String, icon: String, title: String)] = [
        ("app:new-note", "square.and.pencil", "New Note"),
        ("database:new", "tablecells", "New Database"),
        ("daily-planner:open-today", "calendar", "Today’s Note"),
        ("daily-planner:open-planner", "calendar.day.timeline.left", "Planner"),
        ("tasks:open", "checklist", "Tasks"),
        ("app:drawbridge", "magnifyingglass", "Find a Note"),
    ]
    let rows = NewTabList.choices.compactMap { choice in CommandList.all.first { $0.id == choice.id }.map { (command: $0, icon: choice.icon, title: choice.title) } }
    private(set) var chosen = 0 { didSet { needsDisplay = true } }
    private var hasKeyboard: Bool { window?.firstResponder === self }

    init() {
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.list)
        setAccessibilityLabel("New tab")
        setAccessibilityChildren(rows.indices.map { NewTabRow(self, $0) })
        NotificationCenter.default.addObserver(self, selector: #selector(changed), name: ShortcutStore.changed, object: nil)
    }

    required init?(coder: NSCoder) { nil }
    @objc private func changed() { needsDisplay = true }
    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: Self.width, height: Self.rowHeight * CGFloat(rows.count)) }

    func frame(of n: Int) -> NSRect { NSRect(x: 0, y: CGFloat(n) * Self.rowHeight, width: bounds.width, height: Self.rowHeight) }

    private func row(at point: NSPoint) -> Int? { bounds.contains(point) ? min(rows.count - 1, Int(point.y / Self.rowHeight)) : nil }

    func reset() { chosen = 0 }

    func run(_ n: Int) {
        chosen = n
        (window?.windowController as? MainWindowController)?.run(rows[n].command)
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current
        for (n, row) in rows.enumerated() {
            let box = frame(of: n), isChosen = n == chosen && hasKeyboard
            if isChosen {
                theme.blend(.accent, 0.14, into: .background).setFill()
                NSBezierPath(roundedRect: box.insetBy(dx: 0, dy: 1), xRadius: 6, yRadius: 6).fill()
            }
            let look = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular).applying(.init(hierarchicalColor: theme.color(.accent)))
            if let image = NSImage(systemSymbolName: row.icon, accessibilityDescription: nil)?.withSymbolConfiguration(look) {
                image.draw(in: NSRect(x: 24 - image.size.width / 2, y: box.midY - image.size.height / 2, width: image.size.width, height: image.size.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
            let title = NSAttributedString(string: row.title, attributes: [.font: NSFont.systemFont(ofSize: 14), .foregroundColor: theme.color(.text)])
            title.draw(at: NSPoint(x: 46, y: box.midY - title.size().height / 2))
            guard let keys = ShortcutStore.shared.shortcut(for: row.command)?.symbols else { continue }
            let text = NSAttributedString(string: keys, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: theme.color(.secondary)])
            text.draw(at: NSPoint(x: box.maxX - 12 - text.size().width, y: box.midY - text.size().height / 2))
        }
    }

    // MARK: The mouse

    func pointer(at point: NSPoint, command: Bool) -> NSCursor? { .pointingHand }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if let n = row(at: convert(event.locationInWindow, from: nil)) { chosen = n }
    }

    override func mouseUp(with event: NSEvent) {
        if let n = row(at: convert(event.locationInWindow, from: nil)), n == chosen { run(n) }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        if let n = row(at: convert(event.locationInWindow, from: nil)), n != chosen { chosen = n }
    }

    // MARK: The keyboard

    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }

    override func keyDown(with event: NSEvent) {
        guard event.plainKey else { return super.keyDown(with: event) }
        switch event.specialKey {
        case .downArrow?: chosen = min(chosen + 1, rows.count - 1)
        case .upArrow?: if chosen > 0 { chosen -= 1 } else { leaveUpwards() }
        default:
            if ["\r", "\u{3}", " "].contains(event.charactersIgnoringModifiers), !event.isARepeat { run(chosen) } else { super.keyDown(with: event) }
        }
    }
}

/// One row, for VoiceOver.
private final class NewTabRow: NSAccessibilityElement {
    private weak var list: NewTabList?
    private let n: Int

    init(_ list: NewTabList, _ n: Int) {
        (self.list, self.n) = (list, n)
        super.init()
        setAccessibilityRole(.button)
        setAccessibilityLabel(list.rows[n].title)
        setAccessibilityParent(list)
    }

    override func accessibilityFrame() -> NSRect {
        guard let list, let window = list.window else { return .zero }
        return window.convertToScreen(list.convert(list.frame(of: n), to: nil))
    }

    override func accessibilityPerformPress() -> Bool {
        list?.run(n)
        return true
    }
}
