import AppKit

/// Keys, clicks and drags on a board.
extension BoardView: PointerView {
    // MARK: Keys

    override func keyDown(with event: NSEvent) { if !handle(event) { nextResponder?.keyDown(with: event) } }

    private func handle(_ event: NSEvent) -> Bool {
        let held = event.modifierFlags.intersection([.command, .option, .control, .shift]), key = event.specialKey
        guard let card else { return false }
        if held == .option, key == .leftArrow || key == .rightArrow {
            carry(key == .leftArrow ? -1 : 1)
            return true
        }
        let isReturn = ["\r", "\u{3}"].contains(event.charactersIgnoringModifiers)
        if isReturn, held.isSubset(of: .command) {
            owner.host?.openNote(card.row.path, inSameTab: held == .command)
            return true
        }
        if (key == .f10 && held == .shift) || key == .menu {
            let column = columns[place.column], box = convert(card.frame, from: column.cards)
            menu(place).popUp(positioning: nil, at: NSPoint(x: box.minX, y: box.maxY), in: self)
            return true
        }
        guard held.isEmpty else { return false }
        switch key {
        case .upArrow?:
            if place.card == 0 { return false }
            go(to: Place(column: place.column, card: place.card - 1))
        case .downArrow?:
            if place.card >= columns[place.column].cards.cards.count - 1 { return false }
            go(to: Place(column: place.column, card: place.card + 1))
        case .leftArrow?, .rightArrow?:
            // The next column that has cards.
            let step = key == .leftArrow ? -1 : 1
            var next = place.column + step
            while columns.indices.contains(next), columns[next].cards.cards.isEmpty { next += step }
            if columns.indices.contains(next) { go(to: Place(column: next, card: place.card)) }
        case .home?: go(to: Place(column: place.column, card: 0))
        case .end?: go(to: Place(column: place.column, card: .max))
        case .f2?: owner.host?.rename(note: card.row.path)
        default: return false
        }
        return true
    }

    func menu(_ place: Place) -> NSMenu {
        let row = columns[place.column].cards.cards[place.card].row, menu = NSMenu()
        menu.addItem(WorkItem("Open “\(row.name)”") { [weak self] in self?.owner.host?.openNote(row.path, inSameTab: false) })
        menu.addItem(WorkItem("Rename…") { [weak self] in self?.owner.host?.rename(note: row.path) })
        guard owner.canMoveCards else { return menu }
        menu.addItem(.separator())
        for (n, group) in groups.enumerated() where n != place.column {
            menu.addItem(WorkItem("Move to " + (group.value.isEmpty ? owner.columnName(group).replacingOccurrences(of: "No ", with: "no ") : owner.columnName(group))) { [weak self] in self?.move(place, to: n) })
        }
        return menu
    }

    // MARK: The mouse

    /// The cards take no clicks themselves: the board knows what each is for.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        return hit is BoardCards || hit is BoardColumn || hit is NSClipView ? self : hit
    }

    private func column(at point: NSPoint) -> Int? { columns.firstIndex { point.x >= $0.frame.minX && point.x < $0.frame.maxX } }

    func place(at point: NSPoint) -> Place? {
        guard let n = column(at: point), columns[n].scroll.frame.contains(convert(point, to: columns[n])) else { return nil }
        return columns[n].cards.card(at: convert(point, to: columns[n].cards)).map { Place(column: n, card: $0) }
    }

    private func part(at point: NSPoint, _ place: Place) -> (id: String, piece: GridCell.Piece)? {
        let cards = columns[place.column].cards
        return cards.cards[place.card].part(at: convert(point, to: cards))
    }

    func pointer(at point: NSPoint, command: Bool) -> NSCursor? {
        guard let place = place(at: point) else { return .arrow }
        if let (id, piece) = part(at: point, place), id == "file.name" || piece.link != nil || piece.look == .box { return .pointingHand }
        return owner.canMoveCards ? .openHand : .arrow
    }

    /// Scrolls the column under the pointer, as this view is in front of it.
    override func scrollWheel(with event: NSEvent) {
        if let n = column(at: convert(event.locationInWindow, from: nil)), !isPassingOn {
            isPassingOn = true
            columns[n].scroll.scrollWheel(with: event)
            isPassingOn = false
        } else { super.scrollWheel(with: event) }
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let start = convert(event.locationInWindow, from: nil)
        guard let from = place(at: start) else { return }
        place = from
        let row = columns[from.column].cards.cards[from.card].row, part = part(at: start, from)
        if drag(from, row, start) { return }
        guard let (id, piece) = part else { return }
        if id == "file.name" { owner.host?.openNote(row.path, inSameTab: event.modifierFlags.contains(.command)) } else if let link = piece.link { owner.host?.openLink(link, from: row.path) } else if piece.look == .box, let name = Database.own(id) {
            owner.set(row.path, name, .checkbox(!(row.properties[name] ?? .none).isTrue))
        }
    }

    /// Follows a card until it is let go. False if it was only clicked.
    private func drag(_ from: Place, _ row: DataRow, _ start: NSPoint) -> Bool {
        var isMoved = false, target: Int?
        owner.isHeld = true
        NSEvent.startPeriodicEvents(afterDelay: 0.2, withPeriod: 0.03)
        var at = window?.mouseLocationOutsideOfEventStream ?? .zero
        while let event = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp, .periodic]) {
            if event.type != .periodic { at = event.locationInWindow }
            let point = convert(at, from: nil)
            if !isMoved, event.type == .leftMouseDragged, hypot(point.x - start.x, point.y - start.y) > 4 {
                isMoved = true
                columns[from.column].cards.carried = from.card
            }
            if isMoved {
                // Near an edge, the board moves along.
                let shown = visibleRect, step: CGFloat = point.x < shown.minX + 30 ? -14 : point.x > shown.maxX - 30 ? 14 : 0
                if step != 0, event.type == .periodic { scrollToVisible(NSRect(x: step < 0 ? shown.minX + step : shown.maxX, y: shown.minY, width: abs(step), height: 1)) }
                let now = shown.insetBy(dx: -20, dy: -20).contains(point) ? column(at: point) : nil
                target = owner.canMoveCards && now != from.column ? now : nil
                for (n, column) in columns.enumerated() { column.isTarget = n == target }
                carried.show(row.name, at: point, in: self)
                NSCursor.closedHand.set()
            }
            if event.type == .leftMouseUp { break }
        }
        NSEvent.stopPeriodicEvents()
        carried.removeFromSuperview()
        for column in columns { column.isTarget = false; column.cards.carried = nil }
        owner.isHeld = false
        if isMoved, let target { move(from, to: target) }
        owner.typingEnded()
        return isMoved
    }

    override func rightMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        guard let at = place(at: convert(event.locationInWindow, from: nil)) else { return }
        place = at
        NSMenu.popUpContextMenu(menu(at), with: event, for: self)
    }
}
