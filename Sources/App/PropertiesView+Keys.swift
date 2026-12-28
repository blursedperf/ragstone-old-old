import AppKit

/// The keyboard in the box of properties, as in Reedlight: the arrows move, Return changes and then saves, Delete
/// removes, and Escape goes back to the text.
extension PropertiesView: NSTextViewDelegate {
    func move(to place: Focus) {
        focus = place
        if window?.firstResponder !== self { window?.makeFirstResponder(self) }
        let frame = row(place).flatMap { layout.rows.indices.contains($0) ? layout.rows[$0].frame : nil } ?? (place == .header ? layout.headerFrame : layout.add)
        scrollToVisible(frame)
        needsDisplay = true
    }

    func enterFromBelow() { move(to: isCollapsed ? .header : .add) }

    override func becomeFirstResponder() -> Bool {
        needsDisplay = true
        return true
    }

    override func resignFirstResponder() -> Bool {
        needsDisplay = true
        // Left while choosing its kind, a new property is kept.
        if draft?.choosing != nil {
            DispatchQueue.main.async { [weak self] in
                guard let self, let holder = self.window?.firstResponder, holder !== self, self.draft?.choosing != nil else { return }
                self.choose()
                self.finish(saving: false)
                self.window?.makeFirstResponder(holder)
            }
        }
        return true
    }

    override func keyDown(with event: NSEvent) {
        guard event.modifierFlags.intersection([.command, .option, .control]).isEmpty else { return super.keyDown(with: event) }
        let isBack = event.modifierFlags.contains(.shift)
        switch event.specialKey {
        case .upArrow: step(-1)
        case .downArrow: step(1)
        case .leftArrow: across(-1)
        case .rightArrow: across(1)
        case .tab, .backTab: tab(back: isBack || event.specialKey == .backTab)
        case .carriageReturn, .enter: press()
        case .delete, .backspace, .deleteForward: if let n = row(focus), focus != .kind { remove(n) }
        default:
            if event.keyCode == 53 { if focus == .kind { backToName() } else { properties?.toBody() } } else if event.characters == " " { press() } else { super.keyDown(with: event) }
        }
    }

    private func step(_ by: Int) {
        let last = entries.count - 1
        func at(_ n: Int) -> Focus {
            switch focus { case .type: .type(n); case .name: .name(n); default: .value(n) }
        }
        switch focus {
        case .kind: across(by)
        case .header: if by < 0 { leaveUpwards() } else { if isCollapsed { properties?.toBody() } else { move(to: entries.isEmpty ? .add : .value(0)) } }
        case .add: if by > 0 { properties?.toBody() } else { move(to: entries.isEmpty ? .header : .value(last)) }
        case .type(let n), .name(let n), .value(let n): move(to: n + by < 0 ? .header : n + by > last ? .add : at(n + by))
        }
    }

    private func across(_ by: Int) {
        switch focus {
        case .kind:
            let all = PropertyKind.allCases, now = all.firstIndex(of: draft?.choosing ?? .text)!
            draft?.choosing = all[(now + by + all.count) % all.count]
            changed()
        case .type(let n): if by > 0 { move(to: .name(n)) }
        case .name(let n): move(to: by > 0 ? .value(n) : .type(n))
        case .value(let n): if by < 0 { move(to: .name(n)) }
        default: break
        }
    }

    private func tab(back: Bool) {
        switch focus {
        case .value(let n): back ? move(to: .name(n)) : move(to: n + 1 < entries.count ? .name(n + 1) : .add)
        case .name(let n) where back: move(to: n > 0 ? .value(n - 1) : .header)
        case .name(let n), .type(let n): move(to: .value(n))
        case .header: back ? () : step(1)
        case .add: back ? step(-1) : properties?.toBody()
        case .kind: choose()
        }
    }

    /// Return, Space or a click on what the keyboard is on.
    func press() {
        switch focus {
        case .header:
            isCollapsed.toggle()
            changed()
        case .add: addRow()
        case .kind: choose()
        case .type(let n): showKinds(n)
        case .name, .value: edit(focus)
        }
    }

    // MARK: Changing properties

    func write(_ new: PropertyBlock) { properties?.write(new) }

    func toggle(_ n: Int) {
        let isOn = if case .checkbox(true) = entries[n].property.value { true } else { false }
        write(block.setting(entries[n].property.name, to: .checkbox(!isOn)))
        move(to: .value(n))
    }

    func remove(_ n: Int) {
        guard entries.indices.contains(n) else { return }
        let place = focus
        write(block.removing(entries[n].property.name))
        guard !entries.isEmpty, superview != nil else { properties?.toBody(); return }
        let to = min(n, entries.count - 1)
        move(to: { switch place { case .type: .type(to); case .name: .name(to); default: .value(to) } }())
    }

    func setKind(_ kind: PropertyKind, _ n: Int) {
        let property = entries[n].property
        PropertyKinds.choose(kind, for: property.name, in: used.folder)
        if property.value != .empty || kind.start != .empty { write(block.setting(property.name, to: kind.converted(property.value))) }
        reload()
        changed()
        move(to: .type(n))
    }

    // MARK: Adding

    func addRow() {
        if editing != nil { finish(saving: true) }
        isCollapsed = false
        if draft == nil { draft = Draft() }
        changed()
        edit(.name(entries.count))
    }

    func backToName() {
        draft?.choosing = nil
        edit(.name(entries.count))
    }

    /// Adds the new property with the kind chosen for it.
    func choose() {
        guard let draft, let kind = draft.choosing else { return }
        PropertyKinds.choose(kind, for: draft.name, in: used.folder)
        add(draft.name, kind)
    }

    private func add(_ name: String, _ kind: PropertyKind) {
        (draft, justAdded) = (nil, name)
        write(block.setting(name, to: kind.start))
        guard let n = entries.firstIndex(where: { $0.property.name == name }) else { return }
        if kind == .checkbox { move(to: .value(n)) } else { edit(.value(n)) }
    }

    // MARK: While typing

    func undoManager(for view: NSTextView) -> UndoManager? { editor.undo }

    func textDidChange(_ notification: Notification) {
        guard !editor.hasMarkedText(), let editing else { return }
        if case .value(let n) = editing, kinds[n] == .list, editor.string.hasSuffix(",") {
            addItems()
            return
        }
        changed()
        suggest(all: false)
    }

    func textView(_ view: NSTextView, doCommandBy command: Selector) -> Bool {
        // Escape gives up the field, unless a suggestion has been gone to.
        if command == #selector(NSResponder.cancelOperation(_:)), suggestions.selected < 0 { suggestions.close() }
        if suggestions.handle(command) { return true }
        guard let editing, let n = row(editing) else { return false }
        let isList = editing == .value(n) && n < kinds.count && kinds[n] == .list
        switch command {
        case #selector(NSResponder.insertNewline(_:)):
            if isList, !editor.string.allSatisfy(\.isWhitespace) { addItems() } else { save() }
        case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:)):
            finish(saving: true)
            if self.editing == nil, focus != .kind { tab(back: command == #selector(NSResponder.insertBacktab(_:))) }
        case #selector(NSResponder.cancelOperation(_:)): finish(saving: false)
        case #selector(NSResponder.deleteBackward(_:)):
            guard isList, editor.string.isEmpty, case .list(let items) = entries[n].property.value, !items.isEmpty else { return false }
            setItems(n, Array(items.dropLast()))
        case #selector(NSResponder.moveUp(_:)), #selector(NSResponder.moveDown(_:)):
            guard editing == .value(n), n < kinds.count, kinds[n] == .number, let now = Double(editor.string.isEmpty ? "0" : editor.string) else { return command == #selector(NSResponder.moveDown(_:)) && openSuggestions() }
            let new = Property.Value.number(now + (command == #selector(NSResponder.moveUp(_:)) ? 1 : -1)).typed
            editor.insertText(new, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        default: return false
        }
        return true
    }

    private func save() {
        let isNew = justAdded != nil && justAdded == row(editing ?? .add).flatMap { entries.indices.contains($0) ? entries[$0].property.name : nil }
        finish(saving: true)
        if isNew, editing == nil {
            justAdded = nil
            move(to: .add)
        }
    }

    /// Stops typing. What was typed is saved if it can be, and the keyboard stays on it.
    func finish(saving: Bool) {
        guard let place = editing, let n = row(place) else { return }
        let typed = editor.string.trimmingCharacters(in: .whitespacesAndNewlines)
        stop()
        if n == entries.count, draft != nil { return name(typed, saving: saving) }
        defer { changed() }
        guard saving else { justAdded = nil; return }
        let property = entries[n].property
        if place == .name(n) {
            guard !typed.isEmpty, typed != property.name else { return }
            if let new = block.renaming(property.name, to: typed) { write(new) } else { NSSound.beep() }
        } else if kinds[n] == .list {
            let items = PropertiesLayout.items(property.value), new = Self.items(typed).filter { !items.contains($0) }
            if !new.isEmpty { write(block.setting(property.name, to: .list(items + new))) }
        } else if typed != property.value.typed {
            if let value = kinds[n].read(typed) { write(block.setting(property.name, to: value)) } else { NSSound.beep() }
        }
    }

    /// The name of a new property was typed. One that other notes use has a kind already.
    private func name(_ typed: String, saving: Bool) {
        guard saving, !typed.isEmpty, block.entry(typed) == nil else {
            if saving, let n = entries.firstIndex(where: { $0.property.name == typed }) {
                draft = nil
                changed()
                return move(to: .value(n))
            }
            let hadKeyboard = hasKeyboard
            draft = nil
            changed()
            properties?.gaveUp()
            if superview == nil { if hadKeyboard { properties?.toBody() } } else if hadKeyboard { move(to: .add) }
            return
        }
        draft?.name = typed
        if let kind = used.usual(typed) { return add(typed, kind) }
        draft?.choosing = PropertyKind.guess(typed)
        changed()
        move(to: .kind)
    }

    private static func items(_ typed: String) -> [String] {
        typed.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    /// Adds what was typed to a list, and stays for the next.
    private func addItems() {
        guard case .value(let n)? = editing else { return }
        let items = PropertiesLayout.items(entries[n].property.value)
        setItems(n, items + Self.items(editor.string).filter { !items.contains($0) })
    }

    func setItems(_ n: Int, _ items: [String]) {
        let isTyping = editing == .value(n)
        if isTyping { editor.fill("", Theme.current) }
        write(block.setting(entries[n].property.name, to: .list(items)))
        changed()
        if isTyping { suggest(all: true) }
    }

    // MARK: Suggestions

    /// Names or values that other notes have.
    private func options() -> [String] {
        guard let editing, let n = row(editing) else { return [] }
        if editing == .name(n) { return used.names.filter { block.entry($0) == nil } }
        guard [.text, .list].contains(kinds[n]) else { return [] }
        let have = PropertiesLayout.items(entries[n].property.value)
        return used.values(of: entries[n].property.name).filter { !have.contains($0) }
    }

    func suggest(all: Bool) {
        let typed = editor.string.trimmingCharacters(in: .whitespaces), options = options()
        let fit = all ? options.filter { $0 != typed } : typed.isEmpty ? options : NoteLink.matches(typed, in: options, limit: 30).filter { $0 != typed }
        suggestions.show(fit.prefix(30).map { .init(title: $0) }, at: NSRange(location: 0, length: editor.string.utf16.count), choosing: nil)
    }

    private func openSuggestions() -> Bool {
        suggest(all: true)
        return true
    }

    func accept(_ row: Int) {
        guard suggestions.last.indices.contains(row) else { return }
        editor.insertText(suggestions.last[row].title, replacementRange: NSRange(location: 0, length: editor.string.utf16.count))
        suggestions.close()
        if case .value(let n)? = editing, kinds[n] == .list { addItems() } else { save() }
    }
}
