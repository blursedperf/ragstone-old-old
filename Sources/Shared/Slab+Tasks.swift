import Foundation

/// The Tasks slab: every task in the notes folder, and what can be done with one.
extension DrawbridgeSearch {
    private static let tasksInGroup = 40
    /// New tasks go in this note, in the top folder.
    static let inbox = "Tasks.md"

    /// `whole` holds the titles of the groups to show all of.
    func tasks(whole: Set<String>) -> [DrawbridgeGroup] {
        let all = index.taskItems(), today = Day.today()
        let clock = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let found = taskView.groups(all, today: today, minutes: clock.hour! * 60 + clock.minute!)
        let folder = taskView.folder.isEmpty ? "" : " · in \(taskView.folder)"
        var groups = [DrawbridgeGroup(title: "", results: [
            DrawbridgeResult(title: taskView.show.title, detail: taskView.grouping.title + " · " + taskView.order.title + folder + hint(" · ↩ changes this", phone: " · tap to change"),
                             icon: "line.3.horizontal.decrease", action: .show(.taskView)),
            DrawbridgeResult(title: "Add a task", detail: hint("or type !", phone: ""), icon: "plus", action: .type(DrawbridgeMode.newTask.rawValue)),
        ])]
        groups += found.map { group in
            let shown = whole.contains(group.title) ? group.tasks : Array(group.tasks.prefix(Self.tasksInGroup))
            return DrawbridgeGroup(title: group.title, results: shown.map { taskRow($0, today) }, total: group.tasks.count, showsCount: true)
        }
        if found.isEmpty {
            let text = all.isEmpty ? "No tasks yet. A task is a line in any note that starts with - [ ]" : taskView.show == .done ? "No tasks are done yet." : "Nothing to do: every task is done."
            groups.append(DrawbridgeGroup(title: "", results: [DrawbridgeResult(title: text, icon: "info.circle", action: .none)]))
        }
        return groups
    }

    /// On the slab for a day, what goes without saying there is left out.
    func taskRow(_ item: TaskItem, _ today: Day, on day: Day? = nil) -> DrawbridgeResult {
        let fields = item.fields, title = fields.title
        var detail: [String] = []
        if let due = fields.due, due != day { detail.append(item.isClosed ? due.name : due.name(from: today)) }
        if let time = fields.time { detail.append(time) }
        if fields.priority != .normal { detail.append(fields.priority.name + " priority") }
        detail += fields.tags.map { "#" + $0 }
        if day == nil || DailyNote.day(of: item.note) == nil { detail.append(index.notes[item.note]?.title ?? item.note) }
        var row = DrawbridgeResult(title: title.isEmpty ? "Empty task" : title, detail: detail.joined(separator: " · "), icon: item.task.state.icon,
                                   action: .openTask(item), insert: index.linkName(to: item.note, from: current ?? "").map { "[[\($0)]]" })
        row.task = item
        row.isStruck = item.isClosed
        if !item.isClosed, fields.priority > .medium || fields.due.map({ $0 < today }) == true { row.iconColor = .accent }
        return row
    }

    // MARK: Lists opened from a row

    func actions(for item: TaskItem) -> DrawbridgeGroup {
        let today = Day.today(), fields = item.fields
        func change(_ title: String, _ icon: String, _ change: TaskChange, _ detail: String = "") -> DrawbridgeResult {
            DrawbridgeResult(title: title, detail: detail, icon: icon, action: .change(item, change))
        }
        var rows = [change(item.isClosed ? "Open again" : "Check off", item.isClosed ? "square" : "checkmark.square", .toggle(stamp: today))]
        if !item.isClosed {
            rows.append(item.task.state == .inProgress ? change("Not started", "square", .mark(" ", stamp: nil)) : change("In progress", TaskState.inProgress.icon, .mark("/", stamp: nil)))
            rows.append(change("Cancel", TaskState.cancelled.icon, .mark("-", stamp: nil)))
        }
        rows.append(DrawbridgeResult(title: "Go to it in its note", icon: "doc.text", action: .openTask(item)))
        rows += moves(for: item)
        rows.append(change("Due today", "calendar", .due(today)))
        rows.append(change("Due tomorrow", "calendar", .due(today + 1)))
        rows.append(DrawbridgeResult(title: "Due another day", detail: fields.due.map { "now " + $0.name } ?? "", icon: "calendar.badge.clock", action: .show(.dueDates(item))))
        if fields.due != nil { rows.append(change("No due date", "calendar.badge.minus", .due(nil))) }
        rows += TaskPriority.allCases.reversed().filter { $0 != fields.priority }.map { change($0.name.capitalized + " priority", "flag", .priority($0)) }
        return DrawbridgeGroup(title: fields.title, results: rows)
    }

    func dueDates(for item: TaskItem) -> DrawbridgeGroup {
        let today = Day.today()
        let days = (2..<15).map { today + $0 } + [21, 28].map { today + $0 }
        return DrawbridgeGroup(title: "Due", results: days.map { day in
            DrawbridgeResult(title: day.weekday, detail: [day.name, (day - today) % 7 == 0 ? Self.count((day - today) / 7, "week") + " from today" : ""].filter { !$0.isEmpty }.joined(separator: " · "),
                             icon: "calendar", action: .change(item, .due(day)))
        })
    }

    func taskOptions() -> [DrawbridgeGroup] {
        func rows<T: Equatable>(_ all: [T], _ part: WritableKeyPath<TaskView, T>, _ title: (T) -> String) -> [DrawbridgeResult] {
            all.map { value in
                var view = taskView
                view[keyPath: part] = value
                return DrawbridgeResult(title: title(value), icon: value == taskView[keyPath: part] ? "checkmark" : "circle.dotted", action: .useTaskView(view))
            }
        }
        let folders = Set(index.tasks().map { TaskView.folder(of: $0.note) }).subtracting([""]).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return [
            DrawbridgeGroup(title: "Show", results: rows(TaskView.Show.allCases, \.show, \.title)),
            DrawbridgeGroup(title: "Group", results: rows(TaskView.Grouping.allCases, \.grouping, \.title)),
            DrawbridgeGroup(title: "Order", results: rows(TaskView.Order.allCases, \.order, \.title)),
        ] + (folders.isEmpty ? [] : [DrawbridgeGroup(title: "Folder", results: rows([""] + folders, \.folder) { $0.isEmpty ? "All folders" : $0 })])
    }

    // MARK: Adding

    func newTask(_ text: String) -> [DrawbridgeResult] {
        guard !text.isEmpty else { return [DrawbridgeResult(title: "Type the new task", icon: "plus", action: .none)] }
        let today = Day.today()
        let days: [(String, Day?)] = TaskFields(text).due != nil ? [] : [("due today", today), ("due tomorrow", today + 1), ("due in a week", today + 7)]
        let tasks = ([("", nil)] + days).map { name, day in
            DrawbridgeResult(title: "Add “\(text)”" + (name.isEmpty ? "" : ", " + name), detail: "in \(Self.inbox)", icon: day == nil ? "plus" : "calendar.badge.plus", action: .addTask(text, due: day))
        }
        // What was asked for most likely comes first.
        let own = addToDay(text, isDaily ? day : today)
        return isDaily || TimeRange.leading(text, isTyped: true) != nil ? [own] + tasks : tasks + [own]
    }
}

extension TaskState {
    var icon: String {
        switch self {
        case .open: "square"
        case .inProgress: "square.lefthalf.filled"
        case .done: "checkmark.square"
        case .cancelled: "xmark.square"
        }
    }
}

extension TaskView.Show {
    var title: String { switch self { case .open: "Open tasks"; case .done: "Done tasks"; case .all: "All tasks" } }
}

extension TaskView.Grouping {
    var title: String {
        switch self {
        case .when: "By due date"
        case .priority: "By priority"
        case .folder: "By folder"
        case .note: "By note"
        case .tag: "By tag"
        case .none: "Not grouped"
        }
    }
}

extension TaskView.Order {
    var title: String {
        switch self {
        case .urgency: "Most urgent first"
        case .due: "Soonest first"
        case .priority: "Highest priority first"
        case .note: "As in the notes"
        }
    }
}

/// How tasks are grouped and ordered is kept for next time.
extension TaskView {
    static func saved(in defaults: UserDefaults) -> TaskView {
        var view = TaskView()
        view.grouping = defaults.string(forKey: "taskGrouping").flatMap(Grouping.init) ?? view.grouping
        view.order = defaults.string(forKey: "taskOrder").flatMap(Order.init) ?? view.order
        return view
    }

    func save(in defaults: UserDefaults) {
        defaults.set(grouping.rawValue, forKey: "taskGrouping")
        defaults.set(order.rawValue, forKey: "taskOrder")
    }
}
