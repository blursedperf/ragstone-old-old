import AppKit

/// Opening the Drawbridge, and doing what is chosen in it.
extension MainWindowController {
    @objc func toggleDrawbridge(_ sender: Any?) {
        guard let window else { return }
        if drawbridge.isOpen { drawbridge.close() } else { drawbridge.open(over: window) }
    }

    func setUpDrawbridge() {
        let excerpts = ExcerptReader()
        drawbridge.search = { [weak self] in
            guard let self, let indexer = self.indexer, let finder = self.tabs.finder else { return nil }
            excerpts.root = finder.root
            let editor = self.editor
            return DrawbridgeSearch(root: finder.root, index: indexer.index, usage: self.usage, pins: self.pins, shortcuts: .shared,
                               commands: { [weak self] in self?.availableCommands() ?? [] },
                               current: self.content.file.map(self.path),
                               headings: { editor.note == nil ? [] : NoteFacts(Array(editor.textView.string.utf16)).headings },
                               excerpts: excerpts, text: { [weak self] in self?.text(of: $0) })
        }
        drawbridge.onClose = { excerpts.forget() }
        drawbridge.onPerform = { [weak self] in self?.perform($0) }
        drawbridge.onOutline = { [weak self] change, line in
            guard let self, self.editor.note != nil else { return nil }
            return self.editor.changeOutline(change, line: line)
        }
        drawbridge.onChangeTask = { [weak self] in self?.change($0, $1) }
        drawbridge.onAddTask = { [weak self] in self?.addTask($0, due: $1) }
        drawbridge.onDaily = { [weak self] action in
            switch action {
            case .addToDay(let text, let day): self?.add(text, to: day)
            case .carryOver(let day): self?.carryOver(to: day)
            case .moveTask(let item, let day): self?.move(item, to: day)
            default: break
            }
        }
        drawbridge.onInsert = { [weak self] text in
            guard let self, self.editor.note != nil else { return false }
            let view = self.editor.textView
            view.replace(view.selectedRange(), with: text)
            self.content.focus()
            return true
        }
    }

    @objc func togglePin(_ sender: Any?) {
        if let file = content.file { pins.toggle(path(file)) }
    }

    private func path(_ url: URL) -> String { String(url.path.dropFirst((tabs.finder?.root.path.count ?? 0) + 1)) }

    private func perform(_ action: DrawbridgeResult.Action) {
        guard let finder = tabs.finder else { return }
        switch action {
        case .open(let path, let line):
            guard let file = finder.file(at: path) else { return NSSound.beep() }
            show(file)
            if let line { editor.show(line: line) }
        case .openTask(let item):
            guard let file = finder.file(at: item.note) else { return NSSound.beep() }
            show(file)
            editor.show(line: item.task.line)
            editor.textView.moveToEndOfParagraph(nil)
        case .openDay(let day): open(day)
        case .showFolder(let path):
            showSidebar()
            sidebar.reveal(finder.root.appendingPathComponent(path, isDirectory: true))
        case .create(let name):
            do {
                let file = try Self.makeNote(name, from: content.file ?? finder.root.appendingPathComponent("-"), finder)
                sidebar.refresh()
                show(file)
            } catch {
                let alert = NSAlert(error: error)
                alert.messageText = "“\(name)” could not be made"
                if let window { alert.beginSheetModal(for: window) }
            }
        case .run(let command):
            usage.record(.command, command.id)
            run(command)
        case .useTheme(let name): ThemeStore.shared.choose(name)
        case .show, .showAll, .fold, .type, .change, .addTask, .useTaskView, .chooseDay, .addToDay, .carryOver, .moveTask, .none: break // The Drawbridge does these itself.
        }
    }

    func show(_ file: URL) {
        guard sidebar(open: file) else { return }
        sidebar.setOpenNote(file, reveal: true)
        content.focus()
    }

    // MARK: Commands

    private func availableCommands() -> [Command] {
        CommandList.all.filter { !$0.isHidden && $0.id != "app:drawbridge" && target(for: $0) != nil }
    }

    func run(_ command: Command) {
        guard let (target, item) = target(for: command) else { return NSSound.beep() }
        NSApp.sendAction(command.action, to: target, from: item)
    }

    /// Who would act on a command, starting from whatever in this window had the keyboard, as the
    /// menu bar does. Nil if nothing would, or if it is greyed out in the menus.
    private func target(for command: Command) -> (NSObject, NSMenuItem)? {
        let item = NSMenuItem(title: command.title, action: command.action, keyEquivalent: "")
        item.tag = command.tag
        var chain: [NSResponder] = []
        var next = window?.firstResponder
        while let responder = next, chain.count < 100 {
            chain.append(responder)
            next = responder.nextResponder
        }
        let all: [NSObject?] = chain + [window, self, NSApp, NSApp.delegate as? NSObject]
        guard let target = all.compactMap({ $0 }).first(where: { $0.responds(to: command.action) }) else { return nil }
        let isOn = (target as? NSMenuItemValidation)?.validateMenuItem(item) ?? (target as? NSUserInterfaceValidations)?.validateUserInterfaceItem(item) ?? true
        return isOn ? (target, item) : nil
    }
}
