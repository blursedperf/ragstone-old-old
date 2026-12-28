import AppKit

/// A note on a board: its name, and the properties the view shows that have a value.
struct BoardCard {
    struct Field { var id: String, label: NSAttributedString, cell: GridCell, origin: NSPoint, labelFrame: NSRect }
    private static let pad: CGFloat = 10

    let row: DataRow
    private(set) var frame: NSRect
    private let name: GridCell, nameOrigin: NSPoint
    private var fields: [Field] = []

    init(_ row: DataRow, _ ids: [(id: String, title: String)], at y: CGFloat, width: CGFloat, lines: Int?, value: (DataRow, String) -> DataValue, _ theme: Theme) {
        self.row = row
        // A cell has space round it, which the card has already.
        let gap = GridCell.pad, room = width - 2 * Self.pad
        name = GridCell(.text(row.name), "file.name", width: room + 2 * gap.width, lines: nil, theme)
        nameOrigin = NSPoint(x: Self.pad - gap.width, y: Self.pad - 2 - gap.height)
        var bottom = nameOrigin.y + name.height - gap.height + 2
        for (id, title) in ids {
            let value = value(row, id)
            guard !value.isEmpty, value != .flag(false) else { continue }
            let label = PlannerLook.text(title, PlannerLook.font(11), theme.color(.secondary)), wide = min((label.size().width + 1).rounded(.up), room * 0.4)
            let left = Self.pad + wide + 8, cell = GridCell(value, id, width: width - left - Self.pad + 2 * gap.width, lines: lines, theme)
            fields.append(Field(id: id, label: label, cell: cell, origin: NSPoint(x: left - gap.width, y: bottom + 3 - gap.height), labelFrame: NSRect(x: Self.pad, y: bottom + 5, width: wide, height: 15)))
            bottom += cell.height - 2 * gap.height + 5
        }
        frame = NSRect(x: 0, y: y, width: width, height: bottom + Self.pad - 2)
    }

    /// What is at a point in the column: the name, or part of a field. Nil for the card itself.
    func part(at point: NSPoint) -> (id: String, piece: GridCell.Piece)? {
        let at = NSPoint(x: point.x - frame.minX, y: point.y - frame.minY)
        for (id, cell, origin) in [("file.name", name, nameOrigin)] + fields.map({ ($0.id, $0.cell, $0.origin) }) {
            if let piece = cell.pieces.first(where: { $0.frame.offsetBy(dx: origin.x, dy: origin.y).contains(at) }) { return (id, piece) }
        }
        return nil
    }

    func draw(isChosen: Bool, isCarried: Bool, _ theme: Theme) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        if isCarried { NSGraphicsContext.current?.cgContext.setAlpha(0.45) }
        let shape = NSBezierPath(roundedRect: frame.insetBy(dx: isChosen ? 1 : 0.5, dy: isChosen ? 1 : 0.5), xRadius: 6, yRadius: 6)
        theme.color(.background).setFill()
        shape.fill()
        shape.lineWidth = isChosen ? 2 : 1
        theme.color(isChosen ? .accent : .line).setStroke()
        shape.stroke()
        name.draw(at: NSPoint(x: frame.minX + nameOrigin.x, y: frame.minY + nameOrigin.y), theme)
        for field in fields {
            field.label.draw(in: field.labelFrame.offsetBy(dx: frame.minX, dy: frame.minY))
            field.cell.draw(at: NSPoint(x: frame.minX + field.origin.x, y: frame.minY + field.origin.y), theme)
        }
    }

    /// For VoiceOver.
    var words: String { ([row.name] + fields.map { $0.label.string + " " + $0.cell.pieces.map(\.text.string).joined(separator: ", ") }).joined(separator: ", ") }
}
