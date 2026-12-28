import AppKit

/// A scroll bar in the theme's colours: a round bar with nothing behind it.
final class ScrollBar: NSScroller {
    override class var isCompatibleWithOverlayScrollers: Bool { self == ScrollBar.self }

    override func drawKnob() {
        let isFlat = bounds.width > bounds.height, slot = rect(for: .knob), thin: CGFloat = 7
        let knob = isFlat ? NSRect(x: slot.minX + 2, y: slot.midY - thin / 2, width: slot.width - 4, height: thin) : NSRect(x: slot.midX - thin / 2, y: slot.minY + 2, width: thin, height: slot.height - 4)
        theme.color(.text).withAlphaComponent(0.38).setFill()
        NSBezierPath(roundedRect: knob, xRadius: thin / 2, yRadius: thin / 2).fill()
    }

    override func drawKnobSlot(in slotRect: NSRect, highlight flag: Bool) {}
}

extension NSScrollView {
    /// Scrolls up and down, and perhaps across, with the app's own bars.
    func useOwnScroller(across: Bool = false) {
        verticalScroller = ScrollBar(frame: NSRect(x: 0, y: 0, width: 15, height: 100))
        hasVerticalScroller = true
        guard across else { return }
        horizontalScroller = ScrollBar(frame: NSRect(x: 0, y: 0, width: 100, height: 15))
        hasHorizontalScroller = true
    }
}
