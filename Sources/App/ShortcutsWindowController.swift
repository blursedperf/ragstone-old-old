import AppKit

/// The Keyboard Shortcuts window: every command with its shortcut. Click a shortcut to change it.
final class ShortcutsWindowController: NSWindowController, NSWindowDelegate, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    private struct Row { let command: Command; let menu: String }

    private let store: ShortcutStore
    let table = NSTableView()
    let search = NSSearchField()
    private let hint = NSTextField(wrappingLabelWithString: "")
    private let restoreAll = NSButton(title: "Restore All", target: nil, action: nil)
    private var rows: [Row] = []
    /// The command waiting for its new shortcut.
    private(set) var recording: Command?
    private var monitor: Any?
    /// Asks whether to take a shortcut from the command that has it. Replaced in tests.
    lazy var confirmTaking: (Shortcut, Command) -> Bool = { [weak self] in self?.askToTake($0, $1) ?? false }

    init(_ store: ShortcutStore) {
        self.store = store
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 560), styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "Keyboard Shortcuts"
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 420, height: 300)
        window.delegate = self
        build(window.contentView!)
        filter()
        window.center()
        NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: ShortcutStore.changed, object: store)
    }

    required init?(coder: NSCoder) { nil }

    private func build(_ view: NSView) {
        search.placeholderString = "Search commands or shortcuts"
        search.delegate = self
        for (id, title, width) in [("command", "Command", 230.0), ("menu", "Menu", 90), ("shortcut", "Shortcut", 140)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id))
            (column.title, column.width) = (title, width)
            table.addTableColumn(column)
        }
        table.dataSource = self
        table.delegate = self
        table.rowHeight = 28
        table.usesAlternatingRowBackgroundColors = true
        table.selectionHighlightStyle = .none
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        hint.textColor = .secondaryLabelColor
        hint.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        restoreAll.target = self
        restoreAll.action = #selector(restoreEverything)
        for v in [search, scroll, hint, restoreAll] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
        }
        hint.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        NSLayoutConstraint.activate([
            search.topAnchor.constraint(equalTo: view.topAnchor, constant: 16),
            search.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            search.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            scroll.topAnchor.constraint(equalTo: search.bottomAnchor, constant: 12),
            scroll.leadingAnchor.constraint(equalTo: search.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: search.trailingAnchor),
            hint.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 12),
            hint.leadingAnchor.constraint(equalTo: search.leadingAnchor),
            hint.trailingAnchor.constraint(equalTo: restoreAll.leadingAnchor, constant: -12),
            hint.heightAnchor.constraint(equalToConstant: 30),
            restoreAll.centerYAnchor.constraint(equalTo: hint.centerYAnchor),
            restoreAll.trailingAnchor.constraint(equalTo: search.trailingAnchor),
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
        restoreAll.isEnabled = store.hasChanges
        hint.stringValue = recording == nil ? "Click a shortcut to change it. Grey ones are the same in every Mac app."
            : "Type the new shortcut. Press ⌫ for none, or ⎋ to keep the old one."
    }

    func controlTextDidChange(_ note: Notification) {
        stopRecording()
        filter()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let command = rows[row].command
        switch column?.identifier.rawValue {
        case "command": return cell(NSTextField(labelWithString: command.title))
        case "menu":
            let label = NSTextField(labelWithString: rows[row].menu)
            label.textColor = .secondaryLabelColor
            return cell(label)
        default: return command.isFixed ? fixedShortcut(command) : shortcutButtons(command, row)
        }
    }

    private func cell(_ view: NSView) -> NSView {
        let stack = NSStackView(views: [view])
        stack.alignment = .centerY
        return stack
    }

    private func fixedShortcut(_ command: Command) -> NSView {
        let label = NSTextField(labelWithString: store.shortcut(for: command)?.symbols ?? "")
        label.textColor = .tertiaryLabelColor
        return cell(label)
    }

    private func shortcutButtons(_ command: Command, _ row: Int) -> NSView {
        let isRecording = recording?.id == command.id
        let shown = store.shortcut(for: command)?.symbols
        let button = NSButton(title: isRecording ? "Type it now…" : shown ?? "None", target: self, action: #selector(clickShortcut))
        button.bezelStyle = .accessoryBar
        button.contentTintColor = isRecording ? .controlAccentColor : shown == nil ? .secondaryLabelColor : nil
        button.tag = row
        button.setAccessibilityLabel("Shortcut for \(command.title): \(shown ?? "none")")
        let stack = NSStackView(views: [button])
        if store.isChanged(command), !isRecording {
            let restore = NSButton(image: NSImage(systemSymbolName: "arrow.uturn.backward", accessibilityDescription: "Restore")!, target: self, action: #selector(clickRestore))
            restore.isBordered = false
            restore.tag = row
            restore.toolTip = "Go back to \(command.shortcut?.symbols ?? "none")"
            stack.addArrangedSubview(restore)
        }
        return stack
    }

    // MARK: Changing one

    @objc private func clickShortcut(_ sender: NSButton) {
        let command = rows[sender.tag].command
        if recording?.id == command.id { stopRecording() } else { record(command) }
    }

    @objc private func clickRestore(_ sender: NSButton) {
        stopRecording()
        let command = rows[sender.tag].command
        guard let shortcut = command.shortcut else { return store.set(nil, for: command) }
        assign(shortcut, to: command)
    }

    @objc private func restoreEverything() {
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
        let alert = NSAlert()
        alert.messageText = "\(shortcut.symbols) is the shortcut for “\(owner.title)”"
        alert.informativeText = "If you use it here, “\(owner.title)” will have no shortcut."
        alert.addButton(withTitle: "Use Here")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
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
