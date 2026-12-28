import AppKit

/// Keys and clicks in the Drawbridge.
extension DrawbridgeController {
    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        if isOnSlab, slabKey(command) { return true }
        if !trail.isEmpty, view.field.stringValue.isEmpty, command == #selector(NSResponder.moveLeft(_:)) { back(); return true }
        switch command {
        case #selector(NSResponder.moveDown(_:)): select(view.table.selectedRow + 1, step: 1)
        case #selector(NSResponder.moveUp(_:)): select(view.table.selectedRow - 1, step: -1)
        case #selector(NSResponder.moveToEndOfDocument(_:)), #selector(NSResponder.scrollToEndOfDocument(_:)): select(rows.count - 1, step: -1)
        case #selector(NSResponder.moveToBeginningOfDocument(_:)), #selector(NSResponder.scrollToBeginningOfDocument(_:)): select(0, step: 1)
        case #selector(NSResponder.pageDown(_:)), #selector(NSResponder.scrollPageDown(_:)): select(min(view.table.selectedRow + 10, rows.count - 1), step: -1)
        case #selector(NSResponder.pageUp(_:)), #selector(NSResponder.scrollPageUp(_:)): select(max(view.table.selectedRow - 10, 0), step: 1)
        case #selector(NSResponder.insertNewline(_:)): accept(inserting: NSApp.currentEvent?.modifierFlags.contains(.shift) == true)
        case #selector(NSResponder.cancelOperation(_:)): back()
        case #selector(NSResponder.insertTab(_:)): if let list = selected?.more { open(list) }
        case #selector(NSResponder.insertBacktab(_:)): break
        default: return false
        }
        return true
    }

    /// Left and right, which are free because nothing is typed, and Option with the arrows.
    private func slabKey(_ command: Selector) -> Bool {
        switch command {
        case #selector(NSResponder.moveLeft(_:)) where selected?.strip != nil: choose(day + -1)
        case #selector(NSResponder.moveRight(_:)) where selected?.strip != nil: choose(day + 1)
        case #selector(NSResponder.moveWordLeft(_:)) where slab == .daily: choose(day + -7)
        case #selector(NSResponder.moveWordRight(_:)) where slab == .daily: choose(day + 7)
        case #selector(NSResponder.moveLeft(_:)): if selected == nil { step(-1) } else { closeFolder() }
        case #selector(NSResponder.moveRight(_:)): if selected == nil { step(1) } else { goIn() }
        case #selector(NSResponder.moveWordLeft(_:)): change(.promote)
        case #selector(NSResponder.moveWordRight(_:)): change(.demote)
        case #selector(NSResponder.moveToBeginningOfParagraph(_:)): change(.moveUp)
        case #selector(NSResponder.moveToEndOfParagraph(_:)): change(.moveDown)
        // Option-Up and Option-Down send these first.
        case #selector(NSResponder.moveBackward(_:)), #selector(NSResponder.moveForward(_:)): break
        default: return false
        }
        return true
    }

    private func step(_ offset: Int) {
        let all = Slab.allCases
        show(all[(all.firstIndex(of: slab)! + offset + all.count) % all.count])
    }

    /// Shows another day, with the week chosen so that the arrows go on from there.
    private func choose(_ day: Day) {
        self.day = day
        show(keeping: 0)
    }

    /// Opens a folder, a list, or what can be done with a task or file.
    private func goIn() {
        if let task = selected?.task { return open(.task(task)) }
        if let path = selected?.path, selected?.isOpen == nil { return open(.file(path)) }
        if case .show(let list) = selected?.action { return open(list) }
        guard let result = selected, let isOpen = result.isOpen, case .fold(let path) = result.action else { return }
        if isOpen { select(view.table.selectedRow + 1, step: 1) } else { fold(path) }
    }

    /// Closes a folder, or goes from something in a folder to the folder.
    private func closeFolder() {
        guard let result = selected else { return }
        if result.isOpen == true, case .fold(let path) = result.action { return fold(path) }
        let above = (0..<view.table.selectedRow).last { self.result(at: $0).map { $0.isOpen != nil && $0.indent < result.indent } == true }
        if let above, slab == .coffer || slab == .properties { select(above, step: 1) }
    }

    func open(_ list: DrawbridgeList) {
        trail.append((list, view.table.selectedRow))
        show(keeping: 0)
    }

    private func fold(_ path: String) {
        openFolders.formSymmetricDifference([path])
        // From a property's own list, back to the property.
        show(keeping: trail.popLast()?.row ?? view.table.selectedRow)
    }

    /// Moves a section or changes its level, and stays on its heading.
    private func change(_ change: Outline.Change) {
        guard slab == .outline, case .open(_, let line?) = selected?.action else { return }
        guard let now = onOutline(change, line) else { return NSSound.beep() }
        show(keeping: view.table.selectedRow)
        let row = rows.firstIndex { if case .result(let r) = $0, case .open(_, now) = r.action { true } else { false } }
        if let row { select(row, step: 1) }
    }

    /// One step back: out of a list, then an empty search box, then the note.
    func back() {
        if let last = trail.popLast() { show(keeping: last.row) } else if only != nil { typed() } else if isOnSlab, selected != nil { leaveList() } else if isOnSlab { leave() } else { type("") }
    }

    /// Checks off the chosen task, or opens it again. Returns false if there is none.
    func space() -> Bool {
        guard isOnSlab, let task = selected?.task else { return false }
        if NSApp.currentEvent?.type != .keyDown || NSApp.currentEvent?.isARepeat != true { onChangeTask(task, .toggle(stamp: .today())) }
        return true
    }

    @objc func clicked() {
        guard view.table.clickedRow >= 0 else { return }
        if let strip = selected?.strip, let event = NSApp.currentEvent {
            return choose(strip.items[DayStripView.index(at: view.table.convert(event.locationInWindow, from: nil).x, width: view.table.bounds.width)].day)
        }
        // A click on a task's box is not a click on the task.
        if let event = NSApp.currentEvent, view.table.convert(event.locationInWindow, from: nil).x < DrawbridgeRowView.textEdge, space() { return }
        accept(inserting: NSApp.currentEvent?.modifierFlags.contains(.shift) == true)
    }

    /// What can be done with a file, folder or property, for a click with the other button.
    func menu(for row: Int) -> NSMenu? {
        guard let list = result(at: row)?.more, let search = search() else { return nil }
        let menu = NSMenu()
        menu.allowsContextMenuPlugIns = false
        for result in search.groups(list).flatMap(\.results) {
            let item = menu.addItem(withTitle: result.title, action: #selector(menuChosen), keyEquivalent: "")
            item.target = self
            item.representedObject = result
        }
        return menu
    }

    @objc private func menuChosen(_ item: NSMenuItem) {
        guard let result = item.representedObject as? DrawbridgeResult else { return }
        if case .show(let list) = result.action { return open(list) }
        if case .fold(let path) = result.action { return fold(path) }
        if case .forgetCoffer(let place) = result.action { onForget(place); return show(keeping: view.table.selectedRow) }
        leave()
        onPerform(result.action)
    }

    func accept(inserting: Bool = false) {
        guard let result = selected else { return }
        if inserting {
            guard let text = result.insert else { return NSSound.beep() }
            leave()
            if !onInsert(text) { NSSound.beep() }
            return
        }
        switch result.action {
        case .none: break
        case .type(let text):
            type(text)
            view.field.currentEditor()?.selectedRange = NSRange(location: text.utf16.count, length: 0)
        case .show(let list): open(list)
        case .showAll(let group):
            if isOnSlab {
                wholeGroups.insert(group)
                show(keeping: view.table.selectedRow)
            } else {
                only = group
                show()
            }
        case .change(let task, let change):
            // Back to where the task was in the list.
            let row = trail.first?.row ?? view.table.selectedRow
            trail = []
            onChangeTask(task, change)
            show(keeping: row)
        case .useTaskView(let new):
            taskView = new
            wholeGroups = []
            trail = []
            show(keeping: 0)
        case .addTask(let text, let due):
            onAddTask(text, due)
            show(.tasks)
        case .chooseDay(let day): choose(day)
        case .addToDay(_, let day):
            onDaily(result.action)
            self.day = day
            show(.daily)
        case .carryOver, .moveTask:
            let row = trail.first?.row ?? view.table.selectedRow
            trail = []
            onDaily(result.action)
            show(keeping: row)
        case .forgetCoffer(let place):
            onForget(place)
            back()
        case .fold(let path): fold(path)
        case .showFolder(let path): reveal(path)
        default:
            leave()
            onPerform(result.action)
        }
    }
}
