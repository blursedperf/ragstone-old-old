import AppKit

/// Takes the keyboard while leaving the note's caret where it is.
final class DrawbridgePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// The keyboard stays in the search box, so clicking the list must not take it.
final class DrawbridgeTable: NSTableView {
    override var acceptsFirstResponder: Bool { false }
}

/// The parts of the Drawbridge: a search box, a list of results and a line of hints.
final class DrawbridgeView: NSView {
    let field = NSTextField()
    let table = DrawbridgeTable()
    private let mode = NSTextField(labelWithString: "")
    private let empty = NSTextField(labelWithString: "")
    private let hints = NSTextField(labelWithString: "")
    private let line = NSBox()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        layer?.borderWidth = 1
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 18)
        field.placeholderString = "Search notes and commands"
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.setAccessibilityLabel("Search the Drawbridge")
        mode.font = .systemFont(ofSize: 11, weight: .semibold)
        mode.setContentCompressionResistancePriority(.required, for: .horizontal)
        mode.setContentHuggingPriority(.required, for: .horizontal)
        hints.font = .systemFont(ofSize: 11)
        hints.lineBreakMode = .byTruncatingTail
        hints.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        hints.stringValue = "> commands    + new note    # tags    / headings here    ? shortcuts"
        line.boxType = .custom
        line.borderWidth = 0

        table.addTableColumn(NSTableColumn(identifier: .init("result")))
        table.headerView = nil
        table.style = .plain
        table.backgroundColor = .clear
        table.intercellSpacing = .zero
        table.setAccessibilityLabel("Results")
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        for v in [mode, field, line, scroll, empty, hints] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            mode.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            mode.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            field.leadingAnchor.constraint(equalTo: mode.trailingAnchor, constant: 10),
            field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            field.topAnchor.constraint(equalTo: topAnchor, constant: 14),
            line.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 12),
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.heightAnchor.constraint(equalToConstant: 1),
            scroll.topAnchor.constraint(equalTo: line.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            hints.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 8),
            hints.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            hints.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            hints.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10),
            empty.centerXAnchor.constraint(equalTo: scroll.centerXAnchor),
            empty.topAnchor.constraint(equalTo: scroll.topAnchor, constant: 32),
        ])
    }

    required init?(coder: NSCoder) { nil }

    func show(mode title: String, empty message: String?) {
        mode.stringValue = title
        empty.stringValue = message ?? ""
    }

    /// Layers do not follow light and dark mode by themselves.
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        let theme = Theme.current
        layer?.backgroundColor = (theme.hasOwnChrome ? theme.color(.chrome) : .windowBackgroundColor).withAlphaComponent(1).cgColor
        layer?.borderColor = theme.color(.line).cgColor
        line.fillColor = theme.color(.line)
        field.textColor = theme.color(.text)
        mode.textColor = theme.color(.accent)
        for label in [empty, hints] { label.textColor = theme.color(.secondary) }
    }
}
