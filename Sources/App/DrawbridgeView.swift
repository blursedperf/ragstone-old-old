import AppKit

/// Takes the keyboard while leaving the note's caret where it is.
final class DrawbridgePanel: PointerPanel {
    override var canBecomeKey: Bool { true }
}

/// Where the search is typed.
final class DrawbridgeFieldEditor: PrivateTextView {
    /// Space, which is only typed when it does nothing else. Returns false to leave it alone.
    var onSpace: () -> Bool = { false }

    override func keyDown(with event: NSEvent) {
        if event.charactersIgnoringModifiers == " ", event.modifierFlags.isDisjoint(with: [.command, .option, .control]), !hasMarkedText(), onSpace() { return }
        super.keyDown(with: event)
    }
}

/// The keyboard stays in the search box, so clicking the list must not take it.
final class DrawbridgeTable: PointerTable {
    override var acceptsFirstResponder: Bool { false }
    var onMenu: (Int) -> NSMenu? = { _ in nil }
    override func menu(for event: NSEvent) -> NSMenu? { onMenu(row(at: convert(event.locationInWindow, from: nil))) }
}

/// The parts of the Drawbridge: a search box, a list of results and a line of hints.
final class DrawbridgeView: NSView {
    let field = NSTextField()
    let table = DrawbridgeTable()
    let tabs = SlabTabs()
    private let mode = NSTextField(labelWithString: "")
    private let empty = NSTextField(labelWithString: "")
    private let hints = NSTextField(labelWithString: "")
    private let place = NSButton(), shut = NSButton()
    private var isDocked: Bool { position != .top }
    private var position = DrawbridgePosition.top
    /// Command with a number, which would otherwise choose a tab. Returns false to leave it alone.
    var onNumber: (Int) -> Bool = { _ in false }
    var onPosition: (DrawbridgePosition) -> Void = { _ in }
    var onClose: () -> Void = {}

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 18)
        field.cell?.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.setAccessibilityLabel("Search the Drawbridge")
        mode.font = .systemFont(ofSize: 11, weight: .semibold)
        mode.setContentCompressionResistancePriority(.required, for: .horizontal)
        mode.setContentHuggingPriority(.required, for: .horizontal)
        hints.font = .systemFont(ofSize: 11)
        hints.lineBreakMode = .byTruncatingTail
        hints.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for (button, symbol, tip, action) in [(place, "macwindow", "Where the Drawbridge goes", #selector(choosePlace)), (shut, "xmark", "Close the Drawbridge", #selector(closeClicked))] {
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tip)
            button.symbolConfiguration = .init(pointSize: 12, weight: .regular)
            button.isBordered = false
            button.refusesFirstResponder = true
            button.tip = tip
            button.target = self
            button.action = action
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
        }

        table.addTableColumn(NSTableColumn(identifier: .init("result")))
        table.headerView = nil
        table.style = .plain
        table.backgroundColor = .clear
        table.intercellSpacing = .zero
        table.setAccessibilityLabel("Results")
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.useOwnScroller()
        scroll.drawsBackground = false
        for v in [mode, field, place, shut, tabs, scroll, empty, hints] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        NSLayoutConstraint.activate([
            mode.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            mode.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            field.leadingAnchor.constraint(equalTo: mode.trailingAnchor, constant: 10),
            field.trailingAnchor.constraint(equalTo: place.leadingAnchor, constant: -10),
            place.trailingAnchor.constraint(equalTo: shut.leadingAnchor, constant: -10),
            shut.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            place.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            shut.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            field.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            tabs.topAnchor.constraint(equalTo: field.bottomAnchor, constant: 10),
            tabs.leadingAnchor.constraint(equalTo: leadingAnchor),
            tabs.trailingAnchor.constraint(equalTo: trailingAnchor),
            tabs.heightAnchor.constraint(equalToConstant: SlabTabs.height),
            scroll.topAnchor.constraint(equalTo: tabs.bottomAnchor),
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

    /// `slab` is nil while there are search results.
    func show(mode title: String, slab: Slab?, empty message: String?) {
        mode.stringValue = isDocked ? "" : title
        tabs.show(slab)
        hints.stringValue = isDocked ? "" : slab?.hints ?? "> commands    + new note    ! new task    # tags    / headings here    ? shortcuts"
        empty.stringValue = message ?? ""
    }

    func show(_ position: DrawbridgePosition) {
        self.position = position
        tabs.isNarrow = isDocked
        field.font = .systemFont(ofSize: isDocked ? 13 : 18)
        shut.image = NSImage(systemSymbolName: isDocked ? "sidebar.\(position.rawValue)" : "xmark", accessibilityDescription: shut.tip)
        needsDisplay = true
    }

    @objc private func closeClicked() { onClose() }

    @objc private func choosePlace() {
        let menu = NSMenu()
        for position in DrawbridgePosition.allCases {
            let item = menu.addItem(withTitle: position.title, action: #selector(placeChosen), keyEquivalent: "")
            item.target = self
            item.tag = position.tag
            item.state = position == self.position ? .on : .off
        }
        OpenMenu.show(menu, under: place)
    }

    @objc private func placeChosen(_ item: NSMenuItem) { onPosition(DrawbridgePosition.allCases[item.tag]) }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, field.currentEditor() != nil, event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
           let n = event.charactersIgnoringModifiers.flatMap(Int.init), onNumber(n) { return true }
        return super.performKeyEquivalent(with: event)
    }

    /// Layers do not follow light and dark mode by themselves.
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        let theme = Theme.drawbridge
        layer?.backgroundColor = theme.color(.sidebar).withAlphaComponent(1).cgColor
        layer?.cornerRadius = isDocked ? 0 : 6
        layer?.borderWidth = isDocked ? 0 : 1
        layer?.borderColor = theme.color(.line).cgColor
        for button in [place, shut] { button.contentTintColor = theme.color(.secondary) }
        field.textColor = theme.color(.text)
        field.placeholderAttributedString = NSAttributedString(string: isDocked ? "Search" : "Search, or type > + ! # / ?",
                                                               attributes: [.font: field.font!, .foregroundColor: theme.color(.faint)])
        mode.textColor = theme.color(.accent)
        (field.currentEditor() as? NSTextView)?.insertionPointColor = theme.color(.text)
        for label in [empty, hints] { label.textColor = theme.color(.secondary) }
    }
}
