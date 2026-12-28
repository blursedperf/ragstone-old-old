import AppKit

/// A list that opens beside the caret while something is being typed. It never takes the keyboard, so typing goes on.
final class SuggestionList: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    struct Row { var title: String, symbol: String? = nil, hint = "" }
    private static let rowHeight: CGFloat = 24, mostRows = 10

    var onChoose: (Int) -> Void = { _ in }
    var onDismiss: () -> Void = {}
    private(set) var rows: [Row] = []
    /// What was shown when one was chosen, as the list closes first.
    private(set) var last: [Row] = []
    var isOpen: Bool { !rows.isEmpty }
    var selected: Int { table.selectedRow }

    private unowned let textView: NSTextView
    private let label: String
    private let table = PointerTable(), scroll = NSScrollView()
    private lazy var panel = makePanel()

    init(_ textView: NSTextView, label: String) { (self.textView, self.label) = (textView, label) }

    private func makePanel() -> NSPanel {
        let panel = PointerPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.acceptsMouseMovedEvents = true
        let back = NSVisualEffectView()
        back.material = .menu
        back.state = .active
        back.wantsLayer = true
        back.layer?.cornerRadius = 8
        table.addTableColumn(NSTableColumn(identifier: .init("name")))
        table.headerView = nil
        table.style = .plain
        table.backgroundColor = .clear
        table.rowHeight = Self.rowHeight
        table.intercellSpacing = .zero
        table.dataSource = self
        table.delegate = self
        table.target = self
        table.action = #selector(clicked)
        table.setAccessibilityLabel(label)
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.scrollerStyle = .overlay
        back.addSubview(scroll)
        panel.contentView = back
        return panel
    }

    // MARK: Opening and closing

    /// Shows these beside the text at `range`. With none chosen, Return is for the text until an arrow chooses one.
    func show(_ rows: [Row], at range: NSRange, choosing first: Int? = 0) {
        guard !rows.isEmpty, textView.window != nil else { return close() }
        self.rows = rows
        // Before anything lays the table out, which would ask it for rows that have gone.
        table.reloadData()
        place(at: range)
        if let first { select(first) } else { table.deselectAll(nil) }
    }

    func place(at range: NSRange) {
        guard let window = textView.window else { return }
        let text = textView.firstRect(forCharacterRange: range, actualRange: nil)
        let size = NSSize(width: 300, height: CGFloat(min(rows.count, Self.mostRows)) * Self.rowHeight + 8)
        var origin = NSPoint(x: text.minX - 8, y: text.minY - size.height - 4)
        if let screen = window.screen?.visibleFrame {
            if origin.y < screen.minY { origin.y = text.maxY + 4 }
            origin.x = min(origin.x, screen.maxX - size.width)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        scroll.frame = NSRect(x: 0, y: 4, width: size.width, height: size.height - 8)
        table.tableColumns[0].width = size.width
        if panel.parent == nil { window.addChildWindow(panel, ordered: .above) }
    }

    func close() {
        guard isOpen else { return }
        rows = []
        table.reloadData()
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    // MARK: Keys and clicks

    /// Takes the arrow keys, Return, Tab and Escape while the list is open.
    func handle(_ command: Selector) -> Bool {
        guard isOpen else { return false }
        switch command {
        case #selector(NSResponder.moveDown(_:)): select((selected + 1) % rows.count)
        case #selector(NSResponder.moveUp(_:)) where selected < 0: return false
        case #selector(NSResponder.insertNewline(_:)) where selected < 0, #selector(NSResponder.insertTab(_:)) where selected < 0:
            close()
            return false
        case #selector(NSResponder.moveUp(_:)): select((selected - 1 + rows.count) % rows.count)
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)): choose(selected)
        case #selector(NSResponder.cancelOperation(_:)):
            close()
            onDismiss()
        default: return false
        }
        return true
    }

    private func select(_ row: Int) {
        table.selectRowIndexes([row], byExtendingSelection: false)
        table.scrollRowToVisible(row)
    }

    @objc private func clicked() { choose(table.clickedRow) }

    private func choose(_ row: Int) {
        guard rows.indices.contains(row) else { return }
        last = rows
        close()
        onChoose(row)
    }

    // MARK: Rows

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { SuggestionRow() }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let row = rows[row], cell = NSTableCellView(), title = NSTextField(labelWithString: row.title), hint = NSTextField(labelWithString: row.hint)
        title.lineBreakMode = .byTruncatingMiddle
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        hint.textColor = .secondaryLabelColor
        hint.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        cell.textField = title
        let icon = NSImageView()
        icon.image = row.symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        for view in [icon, title, hint] {
            view.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(view)
            view.centerYAnchor.constraint(equalTo: cell.centerYAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
            icon.widthAnchor.constraint(equalToConstant: 18),
            title.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: row.symbol == nil ? 8 : 34),
            hint.leadingAnchor.constraint(greaterThanOrEqualTo: title.trailingAnchor, constant: 8),
            hint.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -10),
        ])
        return cell
    }
}

/// Looks chosen although the list never has the keyboard.
private final class SuggestionRow: NSTableRowView {
    override var isEmphasized: Bool { get { true } set {} }

    override func drawSelection(in dirtyRect: NSRect) {
        Theme.current.color(.fill).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: 4, dy: 0), xRadius: 5, yRadius: 5).fill()
    }
}
