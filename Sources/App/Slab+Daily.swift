import AppKit

/// The Daily slab: a week to choose from, and what the chosen day holds.
extension DrawbridgeSearch {
    /// The notes there are for days, by day.
    private func dailyNotes() -> [Day: String] {
        Dictionary(index.paths.compactMap { path in DailyNote.day(of: path).map { ($0, path) } }, uniquingKeysWith: { a, _ in a })
    }

    private func plan(_ path: String?) -> DailyNote { DailyNote(Array((path.flatMap(text) ?? "").utf16), path: path ?? "") }

    func daily() -> [DrawbridgeGroup] {
        let today = Day.today(), notes = dailyNotes(), path = notes[day], plan = plan(path)
        // The tasks in other notes, by the days they are for.
        let others = index.taskItems().filter { DailyNote.day(of: $0.note) == nil && ($0.fields.due != nil || $0.fields.scheduled != nil) }
        let here = others.filter { $0.fields.due == day || $0.fields.scheduled == day }.sorted { !$0.isClosed && $1.isClosed }
        let late = day == today ? others.filter { !$0.isClosed && ($0.fields.due ?? today) < today && $0.fields.scheduled != today }
            .sorted { $0.fields.due ?? today < $1.fields.due ?? today } : []

        let all = plan.blocks.compactMap(\.task) + plan.tasks + here
        let progress = all.isEmpty ? "" : "\(all.filter(\.isClosed).count) of \(all.count) done"
        var top = [strip(today, notes, others),
                   DrawbridgeResult(title: day.fullName, detail: path == nil ? "no note yet · ↩ makes it" : progress, icon: path == nil ? "square.and.pencil" : "doc.text", action: .openDay(day)),
                   DrawbridgeResult(title: "Add to this day", detail: "such as 9am-10:30am Torts, or a task", icon: "plus", action: .type(DrawbridgeMode.newTask.rawValue))]
        if let (from, tasks) = unfinished(before: day, plan, notes), day >= today {
            top.append(DrawbridgeResult(title: "Carry over \(Self.count(tasks.count, "task"))", detail: "from \(from.name(from: today))", icon: "arrow.turn.down.right", action: .carryOver(to: day)))
        }
        if day != today { top.append(DrawbridgeResult(title: "Back to today", icon: "arrow.uturn.backward", action: .chooseDay(today))) }

        var groups = [DrawbridgeGroup(title: "", results: top)]
        func add(_ title: String, _ results: [DrawbridgeResult]) {
            if !results.isEmpty { groups.append(DrawbridgeGroup(title: title, results: Array(results.prefix(Self.mostInGroup)), total: results.count, showsCount: true)) }
        }
        add("Schedule", plan.blocks.map { block($0, path ?? "") })
        add("Tasks", (plan.tasks + here).map { taskRow($0, today, on: day) })
        add("Overdue", late.map { taskRow($0, today) })
        add("Other days", notes.keys.filter { $0 != day }.sorted(by: >).prefix(5).map { other in
            DrawbridgeResult(title: other.fullName, detail: abs(other - today) < 2 ? other.name(from: today) : "", icon: "calendar", action: .chooseDay(other))
        })
        return groups
    }

    private func strip(_ today: Day, _ notes: [Day: String], _ others: [TaskItem]) -> DrawbridgeResult {
        let open = others.filter { !$0.isClosed }
        let busy = Set(open.compactMap(\.fields.due) + open.compactMap(\.fields.scheduled))
        let items = day.week(startingOn: Calendar.current.firstWeekday).map { day in
            let own = notes[day].flatMap { index.notes[$0]?.tasks } ?? []
            return DayStrip.Item(day: day, hasNote: notes[day] != nil, hasTasks: busy.contains(day) || own.contains { !$0.isClosed && !$0.fields.title.isEmpty })
        }
        var row = DrawbridgeResult(title: "Week", icon: "", action: .openDay(day))
        row.strip = DayStrip(items: items, chosen: day, today: today)
        return row
    }

    private func block(_ block: DailyNote.Block, _ path: String) -> DrawbridgeResult {
        let state = block.task?.task.state
        var row = DrawbridgeResult(title: block.title, detail: block.time.text, icon: state?.icon ?? "clock", action: block.task.map { .openTask($0) } ?? .open(path, line: block.line))
        row.task = block.task
        row.isStruck = state?.isClosed == true
        return row
    }

    /// The nearest earlier day with tasks still to do that are not in this plan.
    private func unfinished(before day: Day, _ plan: DailyNote, _ notes: [Day: String]) -> (Day, [TaskItem])? {
        // The index says which notes are worth reading.
        for earlier in notes.keys.filter({ $0 < day }).sorted(by: >) where index.notes[notes[earlier]!]?.tasks.contains(where: { !$0.isClosed }) == true {
            let found = plan.unfinished(from: self.plan(notes[earlier]!))
            if !found.isEmpty { return (earlier, found) }
        }
        return nil
    }

    /// What `carryOver` would copy to a day.
    func tasksToCarry(to day: Day) -> [TaskItem] {
        let notes = dailyNotes()
        return unfinished(before: day, plan(notes[day]), notes)?.1 ?? []
    }

    /// Where a task in a day's note can be moved to.
    func moves(for item: TaskItem) -> [DrawbridgeResult] {
        guard let from = DailyNote.day(of: item.note), !item.isClosed else { return [] }
        let today = Day.today()
        return Set([from + 1, today]).filter { $0 != from }.sorted().map { day in
            DrawbridgeResult(title: "Move to \(abs(day - today) < 2 ? day.name(from: today).lowercased() : day.fullName)", icon: "arrow.right", action: .moveTask(item, to: day))
        }
    }

    func addToDay(_ typed: String, _ day: Day) -> DrawbridgeResult {
        let today = Day.today(), (line, section) = DailyNote.line(for: typed)
        let name = day == today ? "today’s note" : day.fullName
        return DrawbridgeResult(title: "Add “\(line.dropFirst(6))” to \(name)", detail: "under \(section.rawValue)", icon: "calendar.day.timeline.left", action: .addToDay(typed, day))
    }
}
