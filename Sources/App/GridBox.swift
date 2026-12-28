import AppKit

/// Where a cell's value is typed, over the cell. A list's items are chips, with the field after them.
final class GridBox: NSView {
    let editor = PropertyEditor.make()
    private(set) lazy var suggestions = SuggestionList(editor, label: "Used in other notes")
    var kind = PropertyKind.text
    var items: [String] = []
    /// The least size it can be, which is the cell's.
    var least = NSSize.zero
    var onRemove: (Int) -> Void = { _ in }
    private var chips: [(frame: NSRect, text: NSAttributedString)] = []

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        addSubview(editor)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    /// Lays out what is in it, and returns how large it should be.
    func fit(room: CGFloat) -> NSSize {
        let theme = Theme.current, one = GridCell.line(theme), pad = GridCell.pad
        let width = min(max(least.width, kind == .list ? 240 : kind == .text ? 180 : 130), max(80, room))
        var x: CGFloat = 0, y: CGFloat = 0
        chips = []
        for item in items {
            let text = GridCell.text(GridCell.shown(.text(item), "").text, theme, theme.color(.text)), wide = min(width - 2 * pad.width, GridCell.size(text, width: 2000).width + 28)
            if x > 0, x + wide > width - 2 * pad.width { (x, y) = (0, y + one + 4) }
            chips.append((NSRect(x: pad.width + x, y: pad.height + y, width: wide, height: one), text))
            x += wide + 4
        }
        if x > 0, width - 2 * pad.width - x < 90 { (x, y) = (0, y + one + 4) }
        let typed = GridCell.text(editor.string + "x", theme, .black, wraps: true), wide = width - 2 * pad.width - x
        let height = max(one, min(GridCell.size(typed, width: wide).height, 10 * one))
        editor.frame = NSRect(x: pad.width + x, y: pad.height + y, width: wide, height: height)
        needsDisplay = true
        return NSSize(width: width, height: max(least.height, pad.height * 2 + y + height))
    }

    private func cross(_ chip: NSRect) -> NSRect { NSRect(x: chip.maxX - 19, y: chip.midY - 8, width: 16, height: 16) }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let n = chips.firstIndex(where: { cross($0.frame).contains(point) }) { onRemove(n) } else { window?.makeFirstResponder(editor) }
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current
        theme.color(.background).setFill()
        bounds.fill()
        for chip in chips {
            theme.blend(.accent, 0.14, into: .background).setFill()
            NSBezierPath(roundedRect: chip.frame, xRadius: 4, yRadius: 4).fill()
            chip.text.draw(in: NSRect(x: chip.frame.minX + 6, y: chip.frame.minY, width: chip.frame.width - 26, height: chip.frame.height))
            PlannerLook.draw(symbol: "xmark", in: cross(chip.frame), size: 8, theme.color(.secondary))
        }
        theme.color(.accent).setStroke()
        let ring = NSBezierPath(rect: bounds.insetBy(dx: 1, dy: 1))
        ring.lineWidth = 2
        ring.stroke()
    }
}

extension GridBox: PointerView {
    func pointer(at point: NSPoint, command: Bool) -> NSCursor? { chips.contains { cross($0.frame).contains(point) } ? .pointingHand : .iBeam }
}
