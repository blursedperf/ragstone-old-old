import AppKit

/// The Keyboard Shortcuts window: every command with its shortcut. Click a shortcut to change it.
final class ShortcutsWindowController: NSWindowController, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate {
    private struct Row { let command: Command; let menu: String }

    private let store: ShortcutStore
    let table = PointerTable()
    let search = PlannerField("search", "Search commands or shortcuts", label: "Search") { _ in }
    private let hint = NSTextField(wrappingLabelWithString: ""), name = NSTextField(labelWithString: "Keyboard Shortcuts")
    private lazy var restoreAll = PlannerButton("restore", "Restore All") { [weak self] in self?.restoreEverything() }
    private let back = ShortcutsView()
    private var rows: [Row] = []
    /// The command waiting for its new shortcut.
    private(set) var recording: Command?
    private var monitor: Any?
    /// Asks whether to take a shortcut from the command that has it. Replaced in tests.
    lazy var confirmTaking: (Shortcut, Command) -> Bool = { [weak self] in self?.askToTake($0, $1) ?? false }

    init(_ store: ShortcutStore) {
        self.store = store
        let window = SideWindow("Keyboard Shortcuts", NSSize(width: 560, height: 580), least: NSSize(width: 440, height: 300))
        super.init(window: window)
        window.contentView = back
        window.onCancel = { [weak window] in window?.performClose(nil) }
        window.delegate = self
        build(back)
        filter()
        window.center()
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: ShortcutStore.changed, object: store)
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: ThemeStore.changed, object: nil)
    }

    required init?(coder: NSCoder) { nil }

    private func build(_ view: NSView) {
        search.onChange = { [weak self] in
            self?.stopRecording()
            self?.filter()
        }
        for (id, width) in [("command", 250.0), ("menu", 90), ("shortcut", 150)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            column.width = width
            table.addTableColumn(column)
        }
        table.dataSource = self
        table.delegate = self
        table.headerView = nil
        table.style = .plain
        table.rowHeight = 34
        table.intercellSpacing = NSSize(width: 8, height: 0)
        table.backgroundColor = .clear
        table.selectionHighlightStyle = .none
        table.canClick = { _ in false }
        table.setAccessibilityLabel("Commands and their shortcuts")
        let scroll = NSScrollView(), box = PlannerFieldBox(search)
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.useOwnScroller()
        hint.font = PlannerLook.font(11)
        name.font = PlannerLook.font(13, .semibold)
        for v in [name, box, scroll, hint, restoreAll] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        hint.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        NSLayoutConstraint.activate([
            name.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            name.centerYAnchor.constraint(equalTo: view.topAnchor, constant: 16),
            box.topAnchor.constraint(equalTo: view.topAnchor, constant: 42),
            box.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            box.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            box.heightAnchor.constraint(equalToConstant: DropDown.height),
            scroll.topAnchor.constraint(equalTo: box.bottomAnchor, constant: 10),
            scroll.leadingAnchor.constraint(equalTo: box.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: box.trailingAnchor),
            hint.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 12),
            hint.leadingAnchor.constraint(equalTo: box.leadingAnchor),
            hint.trailingAnchor.constraint(equalTo: restoreAll.leadingAnchor, constant: -12),
            hint.heightAnchor.constraint(equalToConstant: 30),
            restoreAll.centerYAnchor.constraint(equalTo: hint.centerYAnchor),
            restoreAll.trailingAnchor.constraint(equalTo: box.trailingAnchor),
            hint.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -12),
        ])
    }

    // MARK: The list

    private func filter() {
        let typed = search.stringValue.trimmingCharacters(in: .whitespaces)
        rows = CommandList.menus.flatMap { menu in
            menu.groups.flatMap { $0 }.filter { !$0.isHidden }.map { Row(command: $0, menu: menu.title) }
        }.filter { row in
            typed.isEmpty || row.command.title.localizedStandardContains(typed) || row.menu.localizedStandardContains(typed)
                || store.shortcut(for: row.command)?.symbols.localizedStandardContains(typed) == true
        }
        refresh()
    }

    @objc private func refresh() {
        table.reloadData()
        name.textColor = back.theme.color(.text)
        hint.textColor = back.theme.color(.secondary)
        back.needsDisplay = true
        restoreAll.isEnabled = store.hasChanges
        hint.stringValue = recording == nil ? "Click a shortcut to change it. Grey ones are the same in every Mac app."
            : "Type the new shortcut. Press ⌫ for none, or ⎋ to keep the old one."
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? { ShortcutRow() }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let command = rows[row].command
        func words(_ text: String, _ color: ThemeColor) -> NSView {
            let label = NSTextField(labelWithString: text)
            label.font = PlannerLook.font()
            label.textColor = Theme.drawbridge.color(color)
            label.lineBreakMode = .byTruncatingTail
            return cell([label])
        }
        switch column?.identifier.rawValue {
        case "command": return words(command.title, .text)
        case "menu": return words(rows[row].menu, .secondary)
        // Level with those on the buttons.
        default: return command.isFixed ? words("   " + (store.shortcut(for: command)?.symbols ?? ""), .secondary) : shortcutButtons(command)
        }
    }

    private func cell(_ views: [NSView]) -> NSView {
        let stack = NSStackView(views: views)
        stack.alignment = .centerY
        return stack
    }

    private func shortcutButtons(_ command: Command) -> NSView {
        let isRecording = recording?.id == command.id, shown = store.shortcut(for: command)?.symbols
        let button = PlannerButton("shortcut:" + command.id, isRecording ? "Type it now…" : shown ?? "None", shown == nil && !isRecording ? .bare : .plain) { [weak self] in
            guard let self else { return }
            if self.recording?.id == command.id { self.stopRecording() } else { self.record(command) }
        }
        button.isOn = isRecording
        button.setAccessibilityLabel("Shortcut for \(command.title): \(shown ?? "none")")
        guard store.isChanged(command), !isRecording else { return cell([button]) }
        return cell([button, PlannerButton("restore:" + command.id, "", symbol: "arrow.uturn.backward", .bare, tip: "Go back to \(command.shortcut?.symbols ?? "none")") { [weak self] in self?.restore(command) }])
    }

    // MARK: Changing one

    private func restore(_ command: Command) {
        stopRecording()
        guard let shortcut = command.shortcut else { return store.set(nil, for: command) }
        assign(shortcut, to: command)
    }

    private func restoreEverything() {
        stopRecording()
        store.restoreAll()
    }

    /// Takes every key press until there is a shortcut, before the menus can act on it.
    func record(_ command: Command) {
        stopRecording()
        recording = command
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.recording != nil, event.window === self.window else { return event }
            self.press(event)
            return nil
        }
        refresh()
    }

    func press(_ event: NSEvent) {
        guard let command = recording, let shortcut = Shortcut(event) else { return }
        if shortcut.modifiers.isEmpty, shortcut.key == "escape" { return stopRecording() }
        if shortcut.modifiers.isEmpty, shortcut.key == "delete" {
            stopRecording()
            return store.set(nil, for: command)
        }
        if let problem = shortcut.problem {
            NSSound.beep()
            hint.stringValue = problem
            return
        }
        if let owner = store.owner(of: shortcut), owner.isFixed {
            NSSound.beep()
            hint.stringValue = "\(shortcut.symbols) is always \(owner.title)."
            return
        }
        stopRecording()
        assign(shortcut, to: command)
    }

    private func assign(_ shortcut: Shortcut, to command: Command) {
        if let owner = store.owner(of: shortcut), owner.id != command.id, !confirmTaking(shortcut, owner) { return }
        store.set(shortcut, for: command)
    }

    private func askToTake(_ shortcut: Shortcut, _ owner: Command) -> Bool {
        Dialog("\(shortcut.symbols) is the shortcut for “\(owner.title)”", "If you use it here, “\(owner.title)” will have no shortcut.", buttons: [("Use Here", .prominent), ("Cancel", .plain)]).run() == 0
    }

    private func stopRecording() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard recording != nil else { return }
        recording = nil
        refresh()
    }

    func windowDidResignKey(_ notification: Notification) { stopRecording() }
    func windowWillClose(_ notification: Notification) { stopRecording() }
}

private final class ShortcutsView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        theme.color(.sidebar).withAlphaComponent(1).setFill()
        bounds.fill()
    }
}

/// With a line under it.
private final class ShortcutRow: NSTableRowView {
    override func drawBackground(in dirtyRect: NSRect) {
        Theme.drawbridge.color(.hairline).setFill()
        NSRect(x: 0, y: bounds.height - 1, width: bounds.width, height: 1).fill()
    }
}
