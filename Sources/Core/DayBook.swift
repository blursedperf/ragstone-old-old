import Foundation

/// Everything planned, by day: the notes for days, and the tasks in other notes that have dates.
struct DayBook {
    let notes: [Day: String]
    /// The tasks in other notes that are for a day.
    let others: [TaskItem]
    private let index: NoteIndex
    /// A note's text as it is now, which the index may be a moment behind.
    private let text: (String) -> String?

    init(_ index: NoteIndex, text: @escaping (String) -> String?) {
        (self.index, self.text) = (index, text)
        notes = Dictionary(index.paths.compactMap { path in DailyNote.day(of: path).map { ($0, path) } }, uniquingKeysWith: { a, _ in a })
        others = index.taskItems().filter { ($0.fields.due != nil || $0.fields.scheduled != nil) && DailyNote.day(of: $0.note) == nil }
    }

    func path(_ day: Day) -> String { notes[day] ?? DailyNote.path(day) }
    func hasNote(_ day: Day) -> Bool { notes[day] != nil || text(path(day)) != nil }
    func plan(_ day: Day) -> DailyNote { DailyNote(Array((text(path(day)) ?? "").utf16), path: path(day)) }

    /// The tasks in other notes for a day, with those still to do first.
    func others(on day: Day) -> [TaskItem] {
        let found = others.filter { $0.fields.due == day || $0.fields.scheduled == day }
        return found.filter { !$0.isClosed } + found.filter(\.isClosed)
    }

    func overdue(_ today: Day) -> [TaskItem] {
        others.filter { !$0.isClosed && ($0.fields.due ?? today) < today && $0.fields.scheduled != today }
            .sorted { $0.fields.due ?? today < $1.fields.due ?? today }
    }

    /// The days with something still to do.
    func busy() -> Set<Day> {
        let open = others.filter { !$0.isClosed }
        let own = notes.filter { index.notes[$0.value]?.tasks.contains { !$0.isClosed && !$0.fields.title.isEmpty } == true }.keys
        return Set(open.compactMap(\.fields.due) + open.compactMap(\.fields.scheduled)).union(own)
    }

    /// The nearest earlier day with tasks still to do that are not in this plan.
    func unfinished(before day: Day, _ plan: DailyNote) -> (from: Day, tasks: [TaskItem])? {
        // The index says which notes are worth reading.
        for earlier in notes.keys.filter({ $0 < day }).sorted(by: >) where index.notes[notes[earlier]!]?.tasks.contains(where: { !$0.isClosed }) == true {
            let found = plan.unfinished(from: self.plan(earlier))
            if !found.isEmpty { return (earlier, found) }
        }
        return nil
    }

    /// What the planner shows for a day.
    func summary(_ day: Day, today: Day) -> DaySummary {
        let path = path(day), units = Array((text(path) ?? "").utf16), plan = DailyNote(units, path: path)
        var summary = DaySummary(day: day, hasNote: hasNote(day))
        summary.blocks = plan.blocks.map { PlanItem($0, path, day) }
        summary.tasks = plan.tasks.map { PlanItem($0, day) }
        summary.others = others(on: day).map { PlanItem($0, day) }
        summary.notes = DailyNote.notes(in: units)
        if day == today {
            summary.overdue = overdue(today).map { PlanItem($0, $0.fields.due ?? today) }
            if let (from, tasks) = unfinished(before: day, plan) { summary.unfinished = .init(count: tasks.count, from: from) }
        }
        return summary
    }
}

struct DaySummary: Equatable {
    struct Unfinished: Equatable { var count: Int; var from: Day }
    var day: Day
    var hasNote: Bool
    var blocks: [PlanItem] = []
    /// The tasks in its own note, then those in other notes.
    var tasks: [PlanItem] = [], others: [PlanItem] = []
    /// Only for today.
    var overdue: [PlanItem] = []
    var unfinished: Unfinished?
    var notes = ""

    private var counted: [PlanItem] { (blocks + tasks + others).filter { $0.task != nil } }
    var total: Int { counted.count }
    var done: Int { counted.filter(\.isClosed).count }
}
