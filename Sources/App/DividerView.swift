import AppKit

/// The line between two panes. Drag it, or reach it with Tab when macOS has keyboard navigation on and
/// use the arrows, with Shift for bigger steps.
final class DividerView: NSView {
    /// Much wider than the line it draws, so that it is easy to catch.
    private static let reach: CGFloat = 3
    private var divider: PaneTree.Divider?
    /// How much of the two panes' room should be before the line, from 0 to 1.
    var onMove: (CGFloat) -> Void = { _ in }
    var onDone: () -> Void = {}

    private var isRow: Bool { divider?.isRow ?? true }

    func show(_ divider: PaneTree.Divider) {
        let turned = divider.isRow != isRow
        self.divider = divider
        frame = divider.line.insetBy(dx: divider.isRow ? -Self.reach : 0, dy: divider.isRow ? 0 : -Self.reach)
        if turned { window?.invalidateCursorRects(for: self) }
        needsDisplay = true
        setAccessibilityElement(true)
        setAccessibilityRole(.splitter)
        setAccessibilityLabel(divider.isRow ? "Line between the panes at its left and right" : "Line between the panes above and below")
    }

    override func draw(_ dirtyRect: NSRect) {
        let isFocused = window?.firstResponder === self
        Theme.current.color(isFocused ? .accent : .line).setFill()
        bounds.insetBy(dx: isRow ? Self.reach : 0, dy: isRow ? 0 : Self.reach).insetBy(dx: isRow && isFocused ? -1 : 0, dy: !isRow && isFocused ? -1 : 0).fill()
    }

    // MARK: Mouse

    override var mouseDownCanMoveWindow: Bool { false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: isRow ? .resizeLeftRight : .resizeUpDown) }
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) { onDone() }

    override func mouseDragged(with event: NSEvent) {
        guard let room = divider?.room, let place = superview?.convert(event.locationInWindow, from: nil) else { return }
        move(to: isRow ? (place.x - room.minX) / room.width : (place.y - room.minY) / room.height)
    }

    private func move(to place: CGFloat) { if place.isFinite { onMove(place) } }

    // MARK: Keyboard

    override var acceptsFirstResponder: Bool { NSApp.isFullKeyboardAccessEnabled }
    override var canBecomeKeyView: Bool { acceptsFirstResponder && !isHiddenOrHasHiddenAncestor }

    override func becomeFirstResponder() -> Bool {
        needsDisplay = true
        return true
    }

    override func resignFirstResponder() -> Bool {
        needsDisplay = true
        return true
    }

    override func keyDown(with event: NSEvent) {
        let keys = isRow ? [NSLeftArrowFunctionKey, NSRightArrowFunctionKey] : [NSUpArrowFunctionKey, NSDownArrowFunctionKey]
        guard let divider, let code = event.charactersIgnoringModifiers?.unicodeScalars.first, let n = keys.firstIndex(of: Int(code.value)) else { return super.keyDown(with: event) }
        let now = isRow ? (divider.line.midX - divider.room.minX) / divider.room.width : (divider.line.midY - divider.room.minY) / divider.room.height
        move(to: now + (event.modifierFlags.contains(.shift) ? 0.15 : 0.04) * (n == 0 ? -1 : 1))
        onDone()
    }
}
