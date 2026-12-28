import AppKit

/// Clicks and drags in a database's table.
extension GridView: PointerView {
    enum Part { case edge(Int), heading(Int), group(Int), cell(Place, GridCell.Piece?) }

    func part(at point: NSPoint) -> Part? {
        guard let grid, let line = line(at: point.y) else { return nil }
        if line < 0 {
            if let edge = grid.columns.indices.reversed().first(where: { abs(point.x - left($0) - grid.width($0)) < 5 && (!isPinned || $0 == 0 || point.x > left(0) + grid.width(0)) }) { return .edge(edge) }
            return column(at: point.x).map { .heading($0) }
        }
        if grid.isGroup(line) { return .group(line) }
        guard let column = column(at: point.x), let row = grid.row(line) else { return nil }
        let place = Place(line: line, column: column), box = frame(place), at = NSPoint(x: point.x - box.minX, y: point.y - box.minY)
        return .cell(place, grid.cell(row, column).pieces.first { $0.frame.insetBy(dx: $0.look == .box ? -5 : 0, dy: $0.look == .box ? -5 : -2).contains(at) })
    }

    func pointer(at point: NSPoint, command: Bool) -> NSCursor? {
        guard let grid else { return .arrow }
        switch part(at: point) {
        case .edge: return .resizeLeftRight
        case .heading, .group: return .pointingHand
        case .cell(let place, let piece):
            if grid.columns[place.column] == "file.name" { return piece == nil ? .arrow : .pointingHand }
            if piece?.look == .box || piece?.link != nil { return .pointingHand }
            return Database.own(grid.columns[place.column]) == nil ? .arrow : .iBeam
        case nil: return .arrow
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        // Keeps what was being typed, which can move everything.
        finishTyping(saving: true)
        window?.makeFirstResponder(self)
        guard let grid, let part = part(at: point) else { return }
        switch part {
        case .edge(let column):
            if event.clickCount == 2 { return owner.setWidth(grid.columns[column], nil) }
            size(column, from: event)
        case .heading(let column):
            place = Place(line: -1, column: column)
            if !carry(column, from: event) { owner.sort(by: grid.columns[column], adding: event.modifierFlags.contains(.shift)) }
        case .group(let line):
            place = Place(line: line, column: place.column)
            owner.fold(grid.group(line)!.key)
        case .cell(let place, let piece):
            self.place = place
            guard let row = grid.row(place.line) else { return }
            if piece?.look == .box { return toggle(place) }
            if let link = piece?.link { return owner.host?.openLink(link, from: row.path) ?? () }
            if grid.columns[place.column] == "file.name" {
                if piece != nil { owner.host?.openNote(row.path, inSameTab: event.modifierFlags.contains(.command)) }
            } else { edit(place, isAsked: false) }
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        finishTyping(saving: true)
        window?.makeFirstResponder(self)
        guard let grid else { return }
        switch part(at: point) {
        case .heading(let column), .edge(let column):
            place = Place(line: -1, column: column)
            NSMenu.popUpContextMenu(owner.headingMenu(grid.columns[column]), with: event, for: self)
        case .cell(let place, _):
            self.place = place
            if let row = grid.row(place.line) { NSMenu.popUpContextMenu(owner.rowMenu(row, grid.columns[place.column]), with: event, for: self) }
        default: break
        }
    }

    /// Follows the mouse until it is let go.
    private func follow(_ each: (NSPoint) -> Void) {
        while let event = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            each(convert(event.locationInWindow, from: nil))
            if event.type == .leftMouseUp { return }
        }
    }

    private func size(_ column: Int, from event: NSEvent) {
        guard let grid else { return }
        let id = grid.columns[column], start = event.locationInWindow.x, width = grid.width(column)
        var isMoved = false
        follow { [self] point in
            let new = max(DatabaseView.narrowest, width + convert(point, to: nil).x - start).rounded()
            guard isMoved || abs(new - width) > 2 else { return }
            isMoved = true
            sizing = (id, new)
            owner.arrange()
            displayIfNeeded()
        }
        guard let new = sizing?.width else { return }
        sizing = nil
        owner.setWidth(id, new)
    }

    /// Returns false if the heading was only clicked.
    private func carry(_ column: Int, from event: NSEvent) -> Bool {
        guard let grid else { return false }
        let start = convert(event.locationInWindow, from: nil).x
        var isMoved = false
        follow { [self] point in
            guard isMoved || abs(point.x - start) > 5 else { return }
            isMoved = true
            var before = self.column(at: point.x) ?? (point.x < 0 ? 0 : grid.columns.count)
            if before < grid.columns.count, point.x > left(before) + grid.width(before) / 2 { before += 1 }
            carrying = (column, before)
            needsDisplay = true
            displayIfNeeded()
        }
        guard isMoved, let before = carrying?.before else { return false }
        carrying = nil
        needsDisplay = true
        if before != column, before != column + 1 { owner.move(grid.columns[column], before: before < grid.columns.count ? grid.columns[before] : nil) }
        return true
    }
}
