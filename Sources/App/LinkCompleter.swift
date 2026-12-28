import AppKit

/// Suggests notes and files while a [[link]] is being typed.
final class LinkCompleter: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private static let rowHeight: CGFloat = 24

    /// Everything that can be linked to.
    var names: () -> [String] = { [] }
    private(set) var matches: [String] = []
    var isOpen: Bool { !matches.isEmpty }

    private unowned let textView: MarkdownTextView
    private let table = NSTableView()
    /// Never takes the keyboard, so typing goes on in the note.
    private lazy var panel = makePanel()
    private var isAccepting = false

    init(_ textView: MarkdownTextView) { self.textView = textView }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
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
        table.setAccessibilityLabel("Link suggestions")
        table.frame = back.bounds
        table.autoresizingMask = [.width, .height]
        back.addSubview(table)
        panel.contentView = back
        return panel
    }

    // MARK: Following the caret

    /// The text between "[[" and the caret.
    private var typedRange: NSRange? {
        let caret = textView.selectedRange()
        guard caret.length == 0, textView.typingLineKind?(caret.location) != .code else { return nil }
        let ns = textView.string as NSString
        let line = ns.lineRange(for: NSRange(location: caret.location, length: 0))
        let before = Array(ns.substring(with: NSRange(location: line.location, length: caret.location - line.location)).utf16.suffix(200))
        guard let open = NoteLink.openLink(in: before) else { return nil }
        return NSRange(location: caret.location - (before.count - open), length: before.count - open)
    }

    func typed() {
        guard !isAccepting, textView.window != nil, !textView.hasMarkedText(), let range = typedRange else { return close() }
        matches = NoteLink.matches((textView.string as NSString).substring(with: range), in: names())
        guard isOpen else { return close() }
        table.reloadData()
        table.selectRowIndexes([0], byExtendingSelection: false)
        show(at: range)
    }

    /// The list only opens on typing. Moving out of the link closes it.
    func caretMoved() {
        if isOpen, typedRange == nil { close() }
    }

    /// Keeps the list beside the text. Typing on the last line scrolls the note too.
    func scrolled() {
        if isOpen, let range = typedRange { show(at: range) }
    }

    private func show(at range: NSRange) {
        guard let window = textView.window else { return }
        let text = textView.firstRect(forCharacterRange: range, actualRange: nil)
        let size = NSSize(width: 300, height: CGFloat(matches.count) * Self.rowHeight + 8)
        var origin = NSPoint(x: text.minX - 8, y: text.minY - size.height - 4)
        if let screen = window.screen?.visibleFrame {
            if origin.y < screen.minY { origin.y = text.maxY + 4 }
            origin.x = min(origin.x, screen.maxX - size.width)
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        table.frame = NSRect(x: 0, y: 4, width: size.width, height: size.height - 8)
        if panel.parent == nil { window.addChildWindow(panel, ordered: .above) }
    }

    func close() {
        guard isOpen || panel.parent != nil else { return }
        matches = []
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
    }

    // MARK: Keys and clicks

    /// Takes the arrow keys, Return, Tab and Escape while the list is open.
    func handle(_ command: Selector) -> Bool {
        guard isOpen else { return false }
        switch command {
        case #selector(NSResponder.moveDown(_:)): move(1)
        case #selector(NSResponder.moveUp(_:)): move(-1)
        case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.insertTab(_:)): accept(table.selectedRow)
        case #selector(NSResponder.cancelOperation(_:)): close()
        default: return false
        }
        return true
    }

    private func move(_ step: Int) {
        table.selectRowIndexes([(table.selectedRow + step + matches.count) % matches.count], byExtendingSelection: false)
    }

    @objc private func clicked() { accept(table.clickedRow) }

    private func accept(_ row: Int) {
        guard matches.indices.contains(row), let range = typedRange else { return close() }
        let name = matches[row]
        close()
        isAccepting = true
        defer { isAccepting = false }
        let ns = textView.string as NSString
        let isClosed = ns.substring(from: NSMaxRange(range)).hasPrefix("]]")
        textView.replace(range, with: isClosed ? name : name + "]]")
        textView.setSelectedRange(NSRange(location: range.location + name.utf16.count + 2, length: 0))
    }

    // MARK: List

    func numberOfRows(in tableView: NSTableView) -> Int { matches.count }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let cell = NSTableCellView()
        let label = NSTextField(labelWithString: matches[row])
        label.lineBreakMode = .byTruncatingMiddle
        label.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(label)
        cell.textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
            label.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
        ])
        return cell
    }
}
