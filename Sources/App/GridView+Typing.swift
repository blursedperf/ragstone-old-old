import AppKit

/// Typing values into a database's cells.
extension GridView: NSTextViewDelegate {
    func setUpTyping() {
        box.editor.delegate = self
        box.editor.onLeave = { [weak self] in
            // The box is taken away while it still has the keyboard, which is not leaving it.
            guard let self, self.typing != nil, !self.box.isHidden else { return }
            self.finishTyping(saving: true)
        }
        box.suggestions.onChoose = { [weak self] in self?.accept($0) }
        box.onRemove = { [weak self] n in
            guard let self else { return }
            self.box.items.remove(at: n)
            self.changed()
            self.window?.makeFirstResponder(self.box.editor)
        }
        box.isHidden = true
        addSubview(box)
    }

    /// `isAsked` is false for a click, which says nothing if there is nothing to type here.
    func edit(_ new: Place, typing text: String? = nil, isAsked: Bool = true) {
        finishTyping(saving: true)
        guard let grid, let row = grid.row(new.line) else { return }
        let id = grid.columns[new.column]
        guard let name = Database.own(id) else {
            if isAsked { NSSound.beep(); owner.say(id.hasPrefix("formula.") ? "A formula can't be typed over" : "This belongs to the file, and can't be typed here") }
            return
        }
        let value = (row.properties[name] ?? .none).property
        go(to: new)
        box.kind = owner.kind(id, row)
        box.least = frame(new).size
        box.items = []
        if box.kind == .checkbox { return toggle(new) }
        if case .list(let items) = value { box.items = items; box.kind = .list } else if box.kind == .list, value != .empty { box.items = [value.typed] }
        typing = new
        box.isHidden = false
        box.editor.fill(box.kind == .list ? "" : value.typed, .current)
        box.editor.setAccessibilityLabel("\(grid.titles[new.column]) of \(row.name)")
        placeBox()
        window?.makeFirstResponder(box.editor)
        if let text { box.editor.insertText(text, replacementRange: NSRange(location: 0, length: box.editor.string.utf16.count)) } else {
            box.editor.selectAll(nil)
            suggest(all: true)
        }
    }

    func placeBox() {
        guard let typing, !box.isHidden else { return }
        let cell = frame(typing), size = box.fit(room: bounds.width)
        box.frame = NSRect(x: min(max(0, cell.minX), max(0, bounds.width - size.width)), y: cell.minY, width: size.width, height: size.height)
        if box.suggestions.isOpen { box.suggestions.place(at: NSRange(location: 0, length: box.editor.string.utf16.count)) }
    }

    /// Puts the keyboard back on the cell. Returns false if what was typed is no good, which leaves the value as it was.
    @discardableResult
    func finishTyping(saving: Bool) -> Bool {
        guard let place = typing else { return true }
        let typed = box.editor.string.trimmingCharacters(in: .whitespacesAndNewlines), hadKeyboard = window?.firstResponder === box.editor
        typing = nil
        box.suggestions.close()
        box.isHidden = true
        if hadKeyboard { window?.makeFirstResponder(self) }
        needsDisplay = true
        var isGood = true
        if saving, let grid, let row = grid.row(place.line), let name = Database.own(grid.columns[place.column]) {
            let old = (row.properties[name] ?? .none).property
            if box.kind == .list {
                let new = box.items + Self.items(typed).filter { !box.items.contains($0) }
                if new != PropertiesLayout.items(old), !(new.isEmpty && old == .empty) { owner.set(row.path, name, .list(new)) }
            } else if typed != old.typed {
                if let value = box.kind.read(typed) { owner.set(row.path, name, value) } else {
                    isGood = false
                    NSSound.beep()
                    owner.say(box.kind == .number ? "“\(typed)” is not a number" : "“\(typed)” is not a date")
                }
            }
        }
        owner.typingEnded()
        return isGood
    }

    func toggle(_ place: Place) {
        guard let row = grid?.row(place.line), let name = grid.flatMap({ Database.own($0.columns[place.column]) }) else { return NSSound.beep() }
        owner.set(row.path, name, .checkbox(!(row.properties[name] ?? .none).isTrue))
    }

    func clear(_ place: Place) {
        guard let row = grid?.row(place.line), let name = grid.flatMap({ Database.own($0.columns[place.column]) }) else { return NSSound.beep() }
        guard let old = row.properties[name], !old.isEmpty else { return }
        let isList = if case .list = old { true } else { false }
        owner.set(row.path, name, isList ? .list([]) : .empty)
    }

    // MARK: In the field

    func undoManager(for view: NSTextView) -> UndoManager? { box.editor.undo }

    func textDidChange(_ notification: Notification) {
        guard typing != nil, !box.editor.hasMarkedText() else { return }
        if box.kind == .list, box.editor.string.hasSuffix(",") { return addItems() }
        changed()
        suggest(all: false)
    }

    private func changed() { placeBox() }

    func textView(_ view: NSTextView, doCommandBy command: Selector) -> Bool {
        let list = box.suggestions
        // Escape gives up the field, unless a suggestion has been gone to.
        if command == #selector(NSResponder.cancelOperation(_:)), list.selected < 0 { list.close() }
        if list.handle(command) { return true }
        switch command {
        case #selector(NSResponder.insertNewline(_:)):
            if box.kind == .list, !box.editor.string.allSatisfy(\.isWhitespace) { addItems() } else { finishTyping(saving: true) }
        case #selector(NSResponder.insertTab(_:)): if finishTyping(saving: true) { goOn(1) }
        case #selector(NSResponder.insertBacktab(_:)): if finishTyping(saving: true) { goOn(-1) }
        case #selector(NSResponder.cancelOperation(_:)): finishTyping(saving: false)
        case #selector(NSResponder.deleteBackward(_:)):
            guard box.kind == .list, box.editor.string.isEmpty, !box.items.isEmpty else { return false }
            box.items.removeLast()
            changed()
            suggest(all: true)
        case #selector(NSResponder.moveDown(_:)) where !list.isOpen && [.text, .list].contains(box.kind): suggest(all: true)
        case #selector(NSResponder.moveUp(_:)), #selector(NSResponder.moveDown(_:)):
            guard box.kind == .number, let now = Double(box.editor.string.isEmpty ? "0" : box.editor.string) else { return false }
            let new = Property.Value.number(now + (command == #selector(NSResponder.moveUp(_:)) ? 1 : -1)).typed
            box.editor.insertText(new, replacementRange: NSRange(location: 0, length: box.editor.string.utf16.count))
        default: return false
        }
        return true
    }

    private static func items(_ typed: String) -> [String] {
        typed.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    private func addItems() {
        box.items += Self.items(box.editor.string).filter { !box.items.contains($0) }
        box.editor.fill("", .current)
        changed()
        suggest(all: true)
    }

    // MARK: Suggestions

    private func suggest(all: Bool) {
        guard let typing, let grid, let name = Database.own(grid.columns[typing.column]), [.text, .list].contains(box.kind) else { return box.suggestions.close() }
        let typed = box.editor.string.trimmingCharacters(in: .whitespaces), options = owner.values(of: name).filter { !box.items.contains($0) && $0 != typed }
        let fit = all || typed.isEmpty ? options : NoteLink.matches(typed, in: options, limit: 30)
        box.suggestions.show(fit.prefix(30).map { .init(title: $0) }, at: NSRange(location: 0, length: box.editor.string.utf16.count), choosing: nil)
    }

    private func accept(_ row: Int) {
        guard box.suggestions.last.indices.contains(row) else { return }
        box.editor.insertText(box.suggestions.last[row].title, replacementRange: NSRange(location: 0, length: box.editor.string.utf16.count))
        box.suggestions.close()
        if box.kind == .list { addItems() } else { finishTyping(saving: true) }
    }
}
