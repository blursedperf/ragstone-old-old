import AppKit

/// What the planner needs from the window: everything planned, and ways to change the notes it is in.
protocol PlannerHost: AnyObject {
    var dayBook: DayBook? { get }
    func open(_ day: Day)
    func openBeside(_ day: Day)
    func open(_ item: PlanItem)
    func add(_ typed: String, to day: Day)
    func add(_ title: String, at time: TimeRange, on day: Day)
    func jot(_ text: String, on day: Day)
    func carryOver(to day: Day)
    /// These return false if there was nothing to change.
    func move(_ item: PlanItem, _ drop: PlanDrop) -> Bool
    func retime(_ item: PlanItem, _ time: TimeRange) -> Bool
    func change(_ item: TaskItem, _ change: TaskChange)
}

extension MainWindowController: PlannerHost {
    @objc func openPlanner(_ sender: Any?) {
        guard tabs.finder != nil else { return }
        try? panes.open(.planner)
        content.focus()
    }

    /// What Settings says to open at launch, beside the tabs that were open. If that is both, the note gets the keyboard.
    func openAtLaunch() {
        let what = PlannerSettings.atLaunch
        if what == .planner || what == .both { openPlanner(nil) }
        if what == .note || what == .both { open(.today()) }
    }

    func refreshPlanners() { for tab in panes.allTabs { tab.planner?.refresh() } }

    /// After a note was changed from outside its editor.
    func plansChanged() {
        indexer?.refresh()
        refreshPlanners()
    }

    var dayBook: DayBook? { indexer.map { DayBook($0.index) { [weak self] in self?.text(of: $0) } } }

    // MARK: Opening

    func open(_ item: PlanItem) {
        guard let file = tabs.finder?.file(at: item.note) else { return NSSound.beep() }
        show(file)
        editor.show(line: item.line)
        editor.textView.moveToEndOfParagraph(nil)
    }

    /// Opens a day's note in the next pane, so that the planner stays in view.
    func openBeside(_ day: Day) {
        guard let finder = tabs.finder else { return }
        attempt(day) {
            guard let file = try finder.file(at: make(day)) else { return }
            panes.useBeside(for: .file(file))
            show(file)
        }
    }

    // MARK: Changing

    func add(_ title: String, at time: TimeRange, on day: Day) {
        attempt(day) { _ = try edit(make(day)) { DailyNote.add(["- [ ] \(time.text) \(title)"], to: .schedule, in: $0) } }
    }

    /// Adds to a day's notes, with the time it was written.
    func jot(_ text: String, on day: Day) {
        let now = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let line = String(format: "- %02d:%02d ", now.hour ?? 0, now.minute ?? 0) + text
        attempt(day) { _ = try edit(make(day)) { DailyNote.add([line], to: .notes, in: $0) } }
    }

    func retime(_ item: PlanItem, _ time: TimeRange) -> Bool {
        change(item.day) { try edit(item.note) { DailyNote.retime(item, time, in: $0) } }
    }

    func move(_ item: PlanItem, _ drop: PlanDrop) -> Bool {
        change(drop.day) {
            guard let own = DailyNote.day(of: item.note) else {
                guard let task = item.task, drop.day != item.day else { return false }
                return try edit(item.note) { TaskEditor.edit($0, task.task, .day(from: item.day, to: drop.day)) }
            }
            if own == drop.day { return try edit(item.note) { DailyNote.move(item, drop, in: $0) } }
            guard let text = text(of: item.note), let (_, lines) = DailyNote.take(item, for: drop.time, from: Array(text.utf16)) else { return false }
            // Written to its new day before it is taken out of the old one, so that it can't be lost.
            guard try edit(make(drop.day), { DailyNote.put(lines, drop.beside, in: $0) }) else { return false }
            return try edit(item.note) { DailyNote.take(item, for: drop.time, from: $0)?.edit }
        }
    }

    private func change(_ day: Day, _ work: () throws -> Bool) -> Bool {
        var isDone = false
        attempt(day) { isDone = try work() }
        return isDone
    }
}
