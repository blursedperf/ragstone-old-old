import AppKit

/// The edge of a looseleaf page, with its name along it. It is the page's tab: a click brings the page forward, and
/// it can be dragged like one.
final class SpineView: NSView, PointerView {
    var onSelect: () -> Void = {}
    var onClose: () -> Void = {}
    /// It is being dragged, to a point in the window.
    var onCarry: (NSPoint) -> Void = { _ in }
    var onRelease: (NSPoint) -> Void = { _ in }
    var makeMenu: () -> NSMenu? = { nil }

    /// The one before it is folded against it, and has a line there already.
    var isBesideSpine = false { didSet { if isBesideSpine != oldValue { needsDisplay = true } } }
    private var label = "", isSelected = false, isInUse = true, isHovering = false
    var hasKeyboard = false { didSet { if hasKeyboard != oldValue { needsDisplay = true } } }
    private var press: NSPoint?, isDragging = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        clipsToBounds = true
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
        setAccessibilityElement(true)
        setAccessibilityRole(.radioButton)
        setAccessibilitySubrole(.tabButtonSubrole)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    func show(_ label: TabLabel, isSelected: Bool, isInUse: Bool) {
        (self.label, self.isSelected, self.isInUse) = (label.title, isSelected, isInUse)
        tip = label.tip
        setAccessibilityLabel(label.title)
        setAccessibilityValue(isSelected)
        needsDisplay = true
    }

    private var cross: NSRect { NSRect(x: (bounds.width - 20) / 2, y: 6, width: 20, height: 20) }
    private var showsCross: Bool { (isSelected || isHovering) && bounds.width >= 20 }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current
        (isHovering ? theme.blend(.text, 0.06, into: .chrome) : theme.color(.chrome)).setFill()
        bounds.fill()
        theme.color(.line).setFill()
        NSRect(x: bounds.width - 1, y: 0, width: 1, height: bounds.height).fill()
        if !isBesideSpine, frame.minX > 0 { NSRect(x: 0, y: 0, width: 1, height: bounds.height).fill() }
        if isSelected {
            theme.color(isInUse ? .accent : .faint).setFill()
            NSRect(x: 0, y: 0, width: 2, height: bounds.height).fill()
        }
        if showsCross { PlannerLook.draw(symbol: "xmark", in: cross, size: 9, theme.color(.secondary)) }
        let name = PlannerLook.text(label, .systemFont(ofSize: 12, weight: isSelected ? .medium : .regular), theme.color(isSelected && isInUse || isHovering ? .text : .secondary))
        let height = name.size().height.rounded(.up)
        if hasKeyboard { TabShape(theme: theme).ring(bounds.insetBy(dx: 3, dy: 3)) }
        guard bounds.height > 60, let context = NSGraphicsContext.current?.cgContext else { return }
        // Read with the head tilted to the right, as on a book.
        context.saveGState()
        context.translateBy(x: (bounds.width + height) / 2, y: 34)
        context.rotate(by: .pi / 2)
        name.draw(with: NSRect(x: 0, y: 0, width: bounds.height - 44, height: height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        context.restoreGState()
    }

    // MARK: Mouse

    func pointer(at point: NSPoint, command: Bool) -> NSCursor? { .pointingHand }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { isHovering = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { isHovering = false; needsDisplay = true }

    override func mouseDown(with event: NSEvent) { press = event.locationInWindow }

    override func mouseDragged(with event: NSEvent) {
        guard let press else { return }
        let now = event.locationInWindow
        guard isDragging || hypot(now.x - press.x, now.y - press.y) >= 5 else { return }
        if !isDragging { NSCursor.closedHand.set() }
        isDragging = true
        onCarry(now)
    }

    override func mouseUp(with event: NSEvent) {
        defer { (press, isDragging) = (nil, false) }
        if isDragging { return onRelease(event.locationInWindow) }
        guard press != nil else { return }
        // Its page does not slide into view first, so that closing one takes one click.
        if showsCross, cross.insetBy(dx: -3, dy: -3).contains(convert(event.locationInWindow, from: nil)) { onClose() } else { onSelect() }
    }

    override func otherMouseUp(with event: NSEvent) { if event.buttonNumber == 2 { onClose() } else { super.otherMouseUp(with: event) } }
    override func menu(for event: NSEvent) -> NSMenu? { makeMenu() }

    override func accessibilityPerformPress() -> Bool {
        onSelect()
        return true
    }
}
