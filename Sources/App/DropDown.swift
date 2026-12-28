import AppKit

/// Shows what is chosen, and opens a list to choose something else.
final class DropDown: NSButton, PlannerStop {
    static let height: CGFloat = 28
    let key: String
    private let choices: [String], pictures: [NSImage]
    private let change: (Int) -> Void
    var chosen: Int { didSet { shown() } }

    init(_ key: String, _ choices: [String], pictures: [NSImage] = [], chosen: Int, label: String = "", _ change: @escaping (Int) -> Void = { _ in }) {
        (self.key, self.choices, self.pictures, self.change) = (key, choices, pictures, change)
        self.chosen = choices.indices.contains(chosen) ? chosen : 0
        super.init(frame: .zero)
        isBordered = false
        focusRingType = .none
        target = self
        action = #selector(open)
        setAccessibilityRole(.popUpButton)
        if !label.isEmpty { setAccessibilityLabel(label) }
        shown()
    }

    required init?(coder: NSCoder) { nil }

    private func shown() {
        title = choices.indices.contains(chosen) ? choices[chosen] : ""
        setAccessibilityValue(title)
        needsDisplay = true
    }

    @objc private func open() {
        let menu = NSMenu()
        for (n, title) in choices.enumerated() {
            let item = WorkItem(title, isOn: n == chosen) { [weak self] in
                guard let self, n != self.chosen else { return }
                self.chosen = n
                self.change(n)
            }
            if pictures.indices.contains(n) { item.image = pictures[n] }
            menu.addItem(item)
        }
        OpenMenu.show(menu, under: self, isDropDown: true)
    }

    override var isEnabled: Bool { didSet { alphaValue = isEnabled ? 1 : 0.5 } }
    override var acceptsFirstResponder: Bool { isEnabled }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }

    override func keyDown(with event: NSEvent) {
        if [" ", "\r", "\u{3}"].contains(event.charactersIgnoringModifiers) || event.specialKey == .downArrow && event.modifierFlags.contains(.option) { performClick(nil) } else { nextResponder?.keyDown(with: event) }
    }

    private func words(_ theme: Theme) -> NSAttributedString { PlannerLook.text(title, PlannerLook.font(), theme.color(.text)) }

    /// Wide enough for the longest choice.
    override var intrinsicContentSize: NSSize {
        let longest = choices.map { PlannerLook.text($0, PlannerLook.font(), .black).size().width }.max() ?? 0
        return NSSize(width: longest.rounded(.up) + 38 + (pictures.isEmpty ? 0 : 20), height: Self.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = theme, shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        (isHighlighted ? theme.blend(.text, 0.12, into: .background) : theme.color(.background)).setFill()
        shape.fill()
        theme.color(.line).setStroke()
        shape.stroke()
        var x: CGFloat = 10
        if pictures.indices.contains(chosen) {
            let size = pictures[chosen].size
            pictures[chosen].draw(in: NSRect(x: x, y: (bounds.height - size.height) / 2, width: size.width, height: size.height))
            x += 20
        }
        let words = words(theme), height = words.size().height
        words.draw(in: NSRect(x: x, y: ((bounds.height - height) / 2).rounded(), width: max(0, bounds.width - x - 26), height: height))
        PlannerLook.draw(symbol: "chevron.down", in: NSRect(x: bounds.width - 24, y: 0, width: 16, height: bounds.height), size: 9, theme.color(.secondary))
        PlannerLook.ring(self)
    }
}

/// On or off, for a setting.
final class Switch: NSButton, PlannerStop {
    let key: String
    private let change: (Bool) -> Void

    init(_ key: String, _ isOn: Bool, _ change: @escaping (Bool) -> Void) {
        (self.key, self.change) = (key, change)
        super.init(frame: .zero)
        setButtonType(.toggle)
        title = ""
        isBordered = false
        focusRingType = .none
        state = isOn ? .on : .off
        target = self
        action = #selector(pressed)
        setAccessibilityRole(.checkBox)
        setAccessibilitySubrole(.switch)
    }

    required init?(coder: NSCoder) { nil }
    @objc private func pressed() { change(state == .on) }
    override var intrinsicContentSize: NSSize { NSSize(width: 38, height: 22) }
    override var acceptsFirstResponder: Bool { isEnabled }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }

    override func keyDown(with event: NSEvent) {
        if [" ", "\r", "\u{3}"].contains(event.charactersIgnoringModifiers) { if !event.isARepeat { performClick(nil) } } else { nextResponder?.keyDown(with: event) }
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = theme, isOn = state == .on, track = NSRect(x: 1, y: (bounds.height - 20) / 2, width: 36, height: 20)
        (isOn ? theme.color(.fill) : theme.blend(.text, 0.22, into: .sidebar)).setFill()
        NSBezierPath(roundedRect: track, xRadius: 10, yRadius: 10).fill()
        let knob = NSRect(x: isOn ? track.maxX - 17 : track.minX + 3, y: track.minY + 3, width: 14, height: 14)
        (isOn ? theme.color(.onFill) : theme.color(.background)).setFill()
        NSBezierPath(ovalIn: knob).fill()
        guard window?.firstResponder === self else { return }
        let ring = NSBezierPath(roundedRect: track.insetBy(dx: -0.5, dy: -0.5), xRadius: 10.5, yRadius: 10.5)
        ring.lineWidth = 1.5
        theme.color(isOn ? .text : .accent).setStroke()
        ring.stroke()
    }
}
