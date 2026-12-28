import Foundation

/// The Daily slab: a week to choose from, and what the chosen day holds.
extension DrawbridgeSearch {
    func daily() -> [DrawbridgeGroup] {
        let today = Day.today(), book = DayBook(index, text: text), plan = book.plan(day), hasNote = book.hasNote(day)
        let here = book.others(on: day), late = day == today ? book.overdue(today) : []
        let all = plan.blocks.compactMap(\.task) + plan.tasks + here
        let progress = all.isEmpty ? "" : "\(all.filter(\.isClosed).count) of \(all.count) done"
        var top = [strip(today, book)]
        #if os(macOS)
        top.append(DrawbridgeResult(title: "Open in Planner", icon: "calendar.day.timeline.left", action: .openPlanner(day), isButton: true))
        #endif
        top += [DrawbridgeResult(title: day.fullName, detail: hasNote ? progress : hint("no note yet · ↩ makes it", phone: "no note yet · tap to make it"), icon: hasNote ? "doc.text" : "square.and.pencil", action: .openDay(day)),
                   DrawbridgeResult(title: "Add to this day", detail: "such as 9am-10:30am Torts, or a task", icon: "plus", action: .type(DrawbridgeMode.newTask.rawValue))]
        if let (from, tasks) = book.unfinished(before: day, plan), day >= today {
            top.append(DrawbridgeResult(title: "Carry over \(Self.count(tasks.count, "task"))", detail: "from \(from.plainName(from: today))", icon: "arrow.turn.down.right", action: .carryOver(to: day)))
        }
        if day != today { top.append(DrawbridgeResult(title: "Back to today", icon: "arrow.uturn.backward", action: .chooseDay(today))) }

        var groups = [DrawbridgeGroup(title: "", results: top)]
        func add(_ title: String, _ results: [DrawbridgeResult]) {
            if !results.isEmpty { groups.append(DrawbridgeGroup(title: title, results: Array(results.prefix(Self.mostInGroup)), total: results.count, showsCount: true)) }
        }
        add("Schedule", plan.blocks.map { block($0, book.path(day)) })
        add("Tasks", (plan.tasks + here).map { taskRow($0, today, on: day) })
        add("Overdue", late.map { taskRow($0, today) })
        add("Other days", book.notes.keys.filter { $0 != day }.sorted(by: >).prefix(5).map { other in
            DrawbridgeResult(title: other.fullName, detail: abs(other - today) < 2 ? other.name(from: today) : "", icon: "calendar", action: .chooseDay(other))
        })
        return groups
    }

    private func strip(_ today: Day, _ book: DayBook) -> DrawbridgeResult {
        let busy = book.busy()
        let items = day.week(startingOn: PlannerSettings.firstWeekday).map { DayStrip.Item(day: $0, hasNote: book.notes[$0] != nil, hasTasks: busy.contains($0)) }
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

    /// What `carryOver` would copy to a day.
    func tasksToCarry(to day: Day) -> [TaskItem] {
        let book = DayBook(index, text: text)
        return book.unfinished(before: day, book.plan(day))?.tasks ?? []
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
        return DrawbridgeResult(title: "Add “\(line.dropFirst(6))” to \(name)", detail: "under \(section.name)", icon: "calendar.day.timeline.left", action: .addToDay(typed, day))
    }
}
