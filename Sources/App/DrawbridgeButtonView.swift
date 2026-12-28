import AppKit

/// A row of the Drawbridge that is a button. The list takes its clicks and its keys, as for any other row.
final class DrawbridgeButtonView: NSTableCellView {
    static let height: CGFloat = 38
    private let title: String, symbol: String

    init(_ result: DrawbridgeResult) {
        (title, symbol) = (result.title, result.icon)
        super.init(frame: .zero)
        setAccessibilityRole(.button)
        setAccessibilityLabel(title)
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.drawbridge, ink = theme.color(.onFill)
        let words = PlannerLook.text(title, PlannerLook.font(12, .semibold), ink), size = words.size()
        let box = NSRect(x: 16, y: (bounds.height - 26) / 2, width: size.width.rounded(.up) + 40, height: 26)
        theme.color(.fill).setFill()
        NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
        PlannerLook.draw(symbol: symbol, in: NSRect(x: box.minX + 9, y: box.minY, width: 16, height: box.height), size: 11, ink, isEven: true)
        words.draw(at: NSPoint(x: box.minX + 30, y: box.midY - size.height / 2))
    }
}
