import AppKit

/// Everything a click or a drag does in a database's table, from the keyboard.
extension GridView {
    func go(to new: Place) {
        guard let grid, !grid.columns.isEmpty else { return }
        place = Place(line: min(max(new.line, -1), grid.lines.count - 1), column: min(max(new.column, 0), grid.columns.count - 1))
        reveal(place)
        owner.reveal(frame(place), in: self)
    }

    /// The next cell that way, over the groups' headings.
    private func tab(_ step: Int) -> Bool {
        guard let grid else { return false }
        var next = place
        repeat {
            next.column += step
            if grid.isGroup(next.line) || next.line < 0 || !grid.columns.indices.contains(next.column) {
                next = Place(line: next.line + step, column: step > 0 ? 0 : grid.columns.count - 1)
            }
            guard next.line >= 0, next.line < grid.lines.count else { return false }
        } while grid.isGroup(next.line)
        go(to: next)
        return true
    }

    /// Keeps to the cells when what was typed is done with.
    func goOn(_ step: Int) { _ = tab(step) }

    override func keyDown(with event: NSEvent) { if !handle(event) { nextResponder?.keyDown(with: event) } }

    private func handle(_ event: NSEvent) -> Bool {
        guard let grid, !grid.columns.isEmpty else { return false }
        let held = event.modifierFlags.intersection([.command, .option, .control, .shift]), key = event.specialKey
        if place.line < 0, heading(event, held) { return true }
        let page = max(1, Int((bounds.height - GridLayout.heading) / (GridCell.line(.current) + 12)) - 1)
        switch key {
        case .tab? where held.isEmpty: return tab(1)
        case .backTab?: return tab(-1)
        case .upArrow? where held.isEmpty:
            if place.line < 0 { return false }
            go(to: Place(line: place.line - 1, column: place.column))
        case .downArrow? where held.isEmpty:
            if place.line >= grid.lines.count - 1 { return false }
            go(to: Place(line: place.line + 1, column: place.column))
        case .leftArrow? where held.isEmpty: if !fold(true) { go(to: Place(line: place.line, column: place.column - 1)) }
        case .rightArrow? where held.isEmpty: if !fold(false) { go(to: Place(line: place.line, column: place.column + 1)) }
        case .upArrow? where held == .command: go(to: Place(line: 0, column: place.column))
        case .downArrow? where held == .command: go(to: Place(line: grid.lines.count - 1, column: place.column))
        case .leftArrow? where held == .command, .home? where held.isEmpty: go(to: Place(line: place.line, column: 0))
        case .rightArrow? where held == .command, .end? where held.isEmpty: go(to: Place(line: place.line, column: grid.columns.count - 1))
        case .pageUp?: go(to: Place(line: max(0, place.line - page), column: place.column))
        case .pageDown?: go(to: Place(line: place.line + page, column: place.column))
        case .f10? where held == .shift, .menu?: openMenu()
        default: return act(event, held)
        }
        return true
    }

    private func heading(_ event: NSEvent, _ held: NSEvent.ModifierFlags) -> Bool {
        guard let grid else { return false }
        let id = grid.columns[place.column]
        if event.specialKey == .leftArrow || event.specialKey == .rightArrow, held == .option || held == [.option, .shift] {
            let step: CGFloat = held.contains(.shift) ? 4 : 24
            owner.setWidth(id, grid.width(place.column) + (event.specialKey == .leftArrow ? -step : step))
            return true
        }
        guard held.isSubset(of: .shift), [" ", "\r", "\u{3}"].contains(event.charactersIgnoringModifiers) else { return false }
        if !event.isARepeat { owner.sort(by: id, adding: held == .shift) }
        return true
    }

    /// Folds or unfolds the group the keyboard is on. False if it is not on one, or it is so already.
    private func fold(_ isFolded: Bool) -> Bool {
        guard let grid, grid.isGroup(place.line), let key = grid.group(place.line)?.key else { return false }
        if owner.folded.contains(key) != isFolded { owner.fold(key) }
        return true
    }

    private func act(_ event: NSEvent, _ held: NSEvent.ModifierFlags) -> Bool {
        guard let grid, held.isSubset(of: [.shift, .command]), let typed = event.charactersIgnoringModifiers else { return false }
        let isReturn = typed == "\r" || typed == "\u{3}"
        if grid.isGroup(place.line) {
            guard held.isEmpty, isReturn || typed == " " else { return false }
            if !event.isARepeat { owner.fold(grid.group(place.line)!.key) }
            return true
        }
        guard let row = grid.row(place.line) else { return false }
        let id = grid.columns[place.column], isName = id == "file.name"
        if isReturn, isName {
            owner.host?.openNote(row.path, inSameTab: held == .command)
            return true
        }
        guard !held.contains(.command) else { return false }
        if isName {
            guard event.specialKey == .f2 else { return false }
            owner.host?.rename(note: row.path)
            return true
        }
        if owner.kind(id, row) == .checkbox, isReturn || typed == " " || event.specialKey == .f2 {
            if !event.isARepeat { toggle(place) }
        } else if isReturn || event.specialKey == .f2 { edit(place) } else if event.specialKey == .delete || event.specialKey == .deleteForward || typed == "\u{7F}" { clear(place) } else {
            // Anything typed takes the value's place.
            guard let new = event.characters, let first = new.unicodeScalars.first, first.value >= 32, !(0xF700...0xF8FF).contains(first.value) else { return false }
            edit(place, typing: new)
        }
        return true
    }

    private func openMenu() {
        guard let grid else { return }
        let id = grid.columns[place.column], box = frame(place)
        let menu = place.line < 0 ? owner.headingMenu(id) : grid.row(place.line).map { owner.rowMenu($0, id) }
        menu?.popUp(positioning: nil, at: NSPoint(x: box.minX, y: box.maxY), in: self)
    }

    /// Copies the value as it is shown.
    @objc func copy(_ sender: Any?) {
        guard let grid, let row = grid.row(place.line) else { return NSSound.beep() }
        let id = grid.columns[place.column], value = grid.value(row, id)
        NSPasteboard.general.setPrivately(value.items.count > 1 ? value.text : GridCell.shown(value.items.first ?? .none, id).text)
    }

    @objc func paste(_ sender: Any?) {
        guard let text = NSPasteboard.general.string(forType: .string), grid?.row(place.line) != nil else { return NSSound.beep() }
        edit(place, typing: text.split(whereSeparator: \.isNewline).joined(separator: " "))
    }
}
