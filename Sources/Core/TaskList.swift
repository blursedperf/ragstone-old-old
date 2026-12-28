import Foundation

/// A task and the note it is in.
struct TaskItem: Equatable {
    var note: String
    var task: NoteFacts.Task
    var fields: TaskFields

    init(_ note: String, _ task: NoteFacts.Task) { (self.note, self.task, fields) = (note, task, TaskFields(task.text)) }

    var isClosed: Bool { task.state.isClosed }

    /// How much a task needs attention now. When it is due matters most and its priority adjusts
    /// that. One that can't be started yet comes lower.
    func urgency(_ today: Day, minutes now: Int) -> Double {
        if isClosed { return -100 }
        var score = [-3, -1.5, 0, 2, 4, 6][fields.priority.rawValue]
        if let due = fields.due {
            switch due - today {
            case let days where days < 0: score += 15 + Double(min(-days, 14)) * 0.3
            case 0:
                score += 10
                if let time = fields.time {
                    let parts = time.split(separator: ":").compactMap { Int($0) }, left = parts[0] * 60 + parts[1] - now
                    score += left < 0 ? 1.5 : left <= 120 ? 1 : 0.5
                }
            case 1: score += 8
            case let days where days <= 7: score += 8 - Double(days) * 0.6
            case ...14: score += 3
            default: score += 1
            }
        }
        if [fields.scheduled, fields.start].contains(where: { $0.map { $0 > today } == true }) { score -= 4 }
        return score + (task.state == .inProgress ? 1 : 0)
    }
}

/// Which tasks to show, and how.
struct TaskView: Equatable {
    enum Show: String, CaseIterable { case open, done, all }
    enum Order: String, CaseIterable { case urgency, due, priority, note }
    enum Grouping: String, CaseIterable { case when, priority, folder, note, tag, none }

    struct Group: Equatable { var title: String; var tasks: [TaskItem]; var isOverdue = false }

    var show = Show.open
    var order = Order.urgency
    var grouping = Grouping.when
    /// One of the folders at the top, or empty for all.
    var folder = ""

    static func folder(of note: String) -> String { note.contains("/") ? String(note.prefix { $0 != "/" }) : "" }

    /// `all` is in the order of the notes.
    func groups(_ all: [TaskItem], today: Day, minutes: Int) -> [Group] {
        // A folder that has no tasks any more is not worth keeping to.
        let isInFolder = !folder.isEmpty && all.contains { Self.folder(of: $0.note) == folder }
        let shown = all.filter { item in
            (show == .all || item.isClosed == (show == .done)) && (!isInFolder || Self.folder(of: item.note) == folder)
        }
        return grouped(sorted(shown, today, minutes), today)
    }

    private func sorted(_ tasks: [TaskItem], _ today: Day, _ minutes: Int) -> [TaskItem] {
        struct Key { var first, second: Double; var time: String; var place: Int }
        if order == .note { return tasks }
        let keys = tasks.enumerated().map { n, item in
            let due = item.fields.due.map { Double($0 - today) } ?? .infinity, priority = -Double(item.fields.priority.rawValue)
            // On one day, those with no time come first.
            let time = item.fields.due == nil ? "" : item.fields.time ?? ""
            return switch order {
            case .urgency: Key(first: -item.urgency(today, minutes: minutes), second: due, time: time, place: n)
            case .priority: Key(first: priority, second: due, time: time, place: n)
            default: Key(first: due, second: 0, time: time, place: n)
            }
        }
        return keys.sorted { a, b in
            if (a.first, a.second, a.time) != (b.first, b.second, b.time) { return (a.first, a.second, a.time) < (b.first, b.second, b.time) }
            if order == .due, tasks[a.place].fields.priority != tasks[b.place].fields.priority { return tasks[a.place].fields.priority > tasks[b.place].fields.priority }
            return a.place < b.place
        }.map { tasks[$0.place] }
    }

    private static let days = ["Overdue", "Today", "Tomorrow", "Next 7 days", "Later", "No date", "Done"]

    private static func when(_ item: TaskItem, _ today: Day) -> Int {
        if item.isClosed { return 6 }
        guard let due = item.fields.due else { return 5 }
        return switch due - today { case ..<0: 0; case 0: 1; case 1: 2; case ...7: 3; default: 4 }
    }

    private func grouped(_ sorted: [TaskItem], _ today: Day) -> [Group] {
        guard !sorted.isEmpty else { return [] }
        switch grouping {
        case .none: return [Group(title: "All", tasks: sorted)]
        case .when:
            let byDay = Dictionary(grouping: sorted) { Self.when($0, today) }
            return byDay.keys.sorted().map { Group(title: Self.days[$0], tasks: byDay[$0]!, isOverdue: $0 == 0) }
        case .priority:
            let by = Dictionary(grouping: sorted, by: \.fields.priority)
            return by.keys.sorted(by: >).map { Group(title: $0.name.capitalized + " priority", tasks: by[$0]!) }
        case .folder: return named(sorted, "Top folder") { [Self.folder(of: $0.note)] }
        case .tag: return named(sorted, "No tag") { $0.fields.tags.isEmpty ? [""] : $0.fields.tags.map { "#" + $0 } }
        case .note: return named(sorted, "") { [($0.note as NSString).deletingPathExtension] }
        }
    }

    /// By name, with those that have none last.
    private func named(_ tasks: [TaskItem], _ none: String, _ names: (TaskItem) -> [String]) -> [Group] {
        var groups: [String: Group] = [:]
        for task in tasks {
            for name in names(task) { groups[name.lowercased(), default: Group(title: name, tasks: [])].tasks.append(task) }
        }
        let ordered = groups.values.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        return ordered.filter { !$0.title.isEmpty } + ordered.filter { $0.title.isEmpty }.map { Group(title: none, tasks: $0.tasks) }
    }
}

/// Changes tasks in the text of a note.
enum TaskEditor {
    /// Nil if the task is no longer there. It is looked for at its line, and then anywhere, if
    /// only one is the same.
    static func line(of task: NoteFacts.Task, in units: [UInt16]) -> Int? {
        let same = NoteFacts(units).tasks.filter { ($0.mark, $0.text, $0.indent) == (task.mark, task.text, task.indent) }
        return (same.first { $0.line == task.line } ?? (same.count == 1 ? same[0] : nil))?.line
    }

    static func edit(_ units: [UInt16], _ task: NoteFacts.Task, _ change: TaskChange) -> TextEdit? {
        guard let found = line(of: task, in: units) else { return nil }
        let line = BlockParser.parse(units)[found], range = NSRange(location: line.start, length: line.shape.contentLength)
        guard let text = TaskLine.changed(String(decoding: units[range.lowerBound..<range.upperBound], as: UTF16.self), change) else { return nil }
        return TextEdit(range: range, text: text)
    }

    /// Adds a task on a line of its own at the end.
    static func add(_ task: String, due: Day?, to units: [UInt16]) -> TextEdit {
        let end = (units.lastIndex { !U.isSpace($0) } ?? -1) + 1
        return TextEdit(range: NSRange(location: end, length: units.count - end), text: (end > 0 ? "\n" : "") + TaskLine.new(task, due: due) + "\n")
    }
}
