import AppKit

/// What is under the planner's bar.
protocol PlannerPage: PlannerPart {
    /// Where something let go at a point would be moved to. `grip` is how far down it is held.
    func drop(_ item: PlanItem, at point: NSPoint, grip: CGFloat) -> PlanDrop?
    /// Shows that place, if there is one.
    func mark(_ drop: PlanDrop?, _ item: PlanItem)
    func unmark()
}

/// One day: its hours on the left, and its tasks and notes on the right, or below if there is no room.
final class DayPage: NSView, PlannerPage {
    let hours: HoursView
    private let summary: DaySummary
    private let schedule, tasks, notes: PlannerCard
    private let calendar: PlannerCard?
    /// The tasks in the day's own note, which can be put in order.
    private let rows: [PlanItemView]
    private let line = NSBox()

    init(_ summary: DaySummary, _ month: MiniCalendar.Month?, _ planner: PlannerController) {
        self.summary = summary
        let day = summary.day, today = Day.today()
        let blocks = summary.blocks.filter { $0.time.map(planner.hours.shows) == true }, outside = summary.blocks.filter { $0.time.map(planner.hours.shows) == false }
        hours = HoursView(blocks.map { PlanItemView($0, .hours, planner, detail: $0.time.map { $0.text + " · " + $0.length } ?? "") }, planner)
        func head(_ title: String, _ symbol: String, _ more: String, _ button: PlannerButton? = nil) -> PlannerRow {
            let words = PlannerText(more, size: 11, .regular, .secondary, right: true)
            return PlannerRow([(PlannerText(title, size: 13, .semibold, symbol: symbol), nil), (words, more.isEmpty ? 0 : words.width)] + (button.map { [($0, $0.width)] } ?? []))
        }
        func quiet(_ text: String) -> PlannerText { PlannerText(text, size: 12, .regular, .secondary) }
        func form(_ field: PlannerField, _ button: String, _ run: @escaping () -> Void) -> PlannerRow {
            let button = PlannerButton(field.key + ":button", button, run: run)
            return PlannerRow([(PlannerFieldBox(field), nil), (button, button.width)], height: 26)
        }

        // The schedule
        let count = summary.blocks.count
        var parts: [PlannerPart] = [head("Schedule", "clock", count == 0 ? "Click an hour, or drag down them" : "\(count) block\(count == 1 ? "" : "s")"), planner.blockForm()]
        if !outside.isEmpty {
            parts.append(quiet("Outside these hours"))
            parts += outside.map { PlanItemView($0, .row, planner, detail: $0.time?.text ?? "") }
        }
        schedule = PlannerCard(parts + [hours])

        // Tasks
        rows = summary.tasks.map { PlanItemView($0, .row, planner, detail: Self.detail($0, today)) }
        parts = [head("Tasks", "checklist", summary.total == 0 ? "" : "\(summary.done) of \(summary.total) done")]
        if summary.total > 0 { parts.append(PlannerProgress(summary.done, of: summary.total)) }
        if let old = summary.unfinished {
            let button = PlannerButton("carry", "Carry Over") { [weak planner] in planner?.host?.carryOver(to: day) }
            parts.append(PlannerRow([(quiet("\(DrawbridgeSearch.count(old.count, "unfinished task")) from \(old.from == today + -1 ? "yesterday" : old.from.name)"), nil), (button, button.width)], height: 30))
        }
        let add = planner.field("add:" + day.text, "Add a task for this day…", label: "Add a task") { [weak planner] in planner?.host?.add($0, to: day) }
        parts.append(form(add, "Add") { add.submit() })
        parts += rows as [PlannerPart]
        for (title, items) in [("In other notes", summary.others), ("Overdue", summary.overdue)] where !items.isEmpty {
            parts.append(PlannerText("\(title)  \(items.count)", size: 11, .semibold, .secondary))
            parts += items.map { PlanItemView($0, .row, planner, detail: Self.detail($0, today)) }
        }
        if rows.isEmpty, summary.others.isEmpty, summary.overdue.isEmpty { parts.append(quiet("No tasks yet for this day.")) }
        tasks = PlannerCard(parts)

        // Notes
        let beside = PlannerButton("beside", "Open Beside", tip: "Open the day’s note in the next pane") { [weak planner] in planner?.host?.openBeside(day) }
        let jot = planner.field("jot:" + day.text, "Jot a quick note…", label: "Jot a quick note") { [weak planner] in planner?.host?.jot($0, on: day) }
        notes = PlannerCard([head("Notes", "doc.text", "", beside), form(jot, "Save") { jot.submit() },
                             summary.notes.isEmpty ? quiet("Nothing written under Notes yet.") : PlannerNotes(summary.notes)])
        calendar = month.map { MiniCalendar.card($0, planner) }
        super.init(frame: .zero)
        line.boxType = .custom
        line.borderWidth = 0
        line.fillColor = Theme.current.color(.accent)
        line.isHidden = true
        for view in [schedule, tasks, notes, calendar, line].compactMap({ $0 }) { addSubview(view) }
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    private static func detail(_ item: PlanItem, _ today: Day) -> String {
        var parts = item.isOwn ? [] : [(FolderMap.name(item.note) as NSString).deletingPathExtension]
        if item.day < today, !item.isOwn, !item.isClosed { parts.append(item.day.name(from: today)) }
        return (parts + (item.task?.fields.tags.map { "#" + $0 } ?? [])).joined(separator: " · ")
    }

    func fit(_ width: CGFloat) -> CGFloat {
        let margin: CGFloat = 16, gap: CGFloat = 14, all = min(width - 2 * margin, 1180), left = ((width - all) / 2).rounded()
        let isWide = all >= 620, first = isWide ? ((all - gap) * 0.57).rounded() : all, second = isWide ? all - gap - first : all
        let height = schedule.fit(first)
        schedule.frame = NSRect(x: left, y: margin, width: first, height: height)
        var y = isWide ? margin : margin + height + gap
        for card in [tasks, notes, calendar].compactMap({ $0 }) {
            let height = card.fit(second)
            card.frame = NSRect(x: isWide ? left + first + gap : left, y: y, width: second, height: height)
            y += height + gap
        }
        return max(y - gap, schedule.frame.maxY) + margin
    }

    // MARK: Dropping

    func drop(_ item: PlanItem, at point: NSPoint, grip: CGFloat) -> PlanDrop? {
        let place = hours.convert(point, from: self), length = item.time.map { $0.end - $0.start } ?? TimeRange.usual
        if hours.bounds.contains(place) {
            guard item.isOwn else { return nil }
            return PlanDrop(day: summary.day, time: .at(hours.hours.start(hours.height(at: NSPoint(x: 0, y: place.y - grip)), length: length)))
        }
        guard tasks.frame.contains(point), item.isOwn || item.day != summary.day else { return nil }
        var drop = PlanDrop(day: summary.day, time: item.isOwn ? .none : .same)
        guard item.isOwn, let last = rows.last, convert(last.bounds, from: last).maxY + 12 > point.y else { return drop }
        let next = rows.first { convert($0.bounds, from: $0).midY > point.y }
        drop.beside = .init(item: (next ?? last).item, isAfter: next == nil)
        return drop
    }

    func mark(_ drop: PlanDrop?, _ item: PlanItem) {
        unmark()
        guard let drop else { return }
        if case .at(let minute) = drop.time {
            hours.mark = TimeRange(minute, minute + (item.time.map { $0.end - $0.start } ?? TimeRange.usual))
        } else if let beside = drop.beside, let row = rows.first(where: { $0.item == beside.item }) {
            let box = convert(row.bounds, from: row)
            line.frame = NSRect(x: box.minX, y: (beside.isAfter ? box.maxY + 3 : box.minY - 4), width: box.width, height: 2)
            line.isHidden = false
        } else { tasks.isTarget = true }
    }

    func unmark() {
        line.isHidden = true
        hours.mark = nil
        tasks.isTarget = false
    }

    /// Up or down the day's own tasks.
    func neighbour(of item: PlanItem, _ step: Int) -> PlanItem? {
        guard let i = rows.firstIndex(where: { $0.item == item }), rows.indices.contains(i + step) else { return nil }
        return rows[i + step].item
    }
}

/// Seven days side by side, or on several lines if there is no room.
final class WeekPage: NSView, PlannerPage {
    private var columns: [(day: Day, card: PlannerCard)] = []

    init(_ days: [DaySummary], _ planner: PlannerController) {
        super.init(frame: .zero)
        let today = Day.today()
        for summary in days {
            let day = summary.day
            let name = PlannerButton("day:" + day.text, "\(day.shortWeekday) \(day.dayOfMonth)", day == today ? .plain : .bare, tip: "Show \(day.fullName)") { [weak planner] in planner?.go(to: day, .day) }
            name.isOn = day == today
            name.pad = 5
            let note = PlannerButton("note:" + day.text, "", symbol: summary.hasNote ? "doc.text" : "doc.badge.plus", .bare, tip: summary.hasNote ? "Open the note for \(day.name)" : "Make a note for \(day.name)") { [weak planner] in planner?.host?.open(day) }
            let count = PlannerText(summary.total == 0 ? "" : "\(summary.done)/\(summary.total)", size: 11, .regular, .secondary, right: true)
            let field = planner.field("add:" + day.text, "Add…", label: "Add to \(day.fullName)") { [weak planner] in planner?.host?.add($0, to: day) }
            let items = (summary.blocks + summary.tasks + summary.others).map { PlanItemView($0, .week, planner) }
            let card = PlannerCard([PlannerRow([(name, name.width), (count, nil), (note, 22)])] + items, foot: PlannerRow([(PlannerFieldBox(field), nil)], height: 26), pad: 8)
            card.isMarked = day == today
            card.isQuiet = day.isWeekend
            columns.append((day, card))
            addSubview(card)
        }
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    func fit(_ width: CGFloat) -> CGFloat {
        let margin: CGFloat = 12, gap: CGFloat = 8, all = min(width - 2 * margin, 1500), left = ((width - all) / 2).rounded()
        let across = min(7, max(1, Int((all + gap) / (128 + gap)))), each = ((all - CGFloat(across - 1) * gap) / CGFloat(across)).rounded(.down)
        var y = margin
        for start in stride(from: 0, to: 7, by: across) {
            let line = columns[start..<min(7, start + across)].map(\.card)
            let height = line.map { $0.fit(each) }.reduce(across == 7 ? 340 : 120, max)
            for (n, card) in line.enumerated() {
                _ = card.fit(each, least: height)
                card.frame = NSRect(x: left + CGFloat(n) * (each + gap), y: y, width: each, height: height)
            }
            y += height + gap
        }
        return y - gap + margin
    }

    func drop(_ item: PlanItem, at point: NSPoint, grip: CGFloat) -> PlanDrop? {
        columns.first { $0.card.frame.contains(point) && $0.day != item.day }.map { PlanDrop(day: $0.day) }
    }

    func mark(_ drop: PlanDrop?, _ item: PlanItem) { for column in columns { column.card.isTarget = column.day == drop?.day } }
    func unmark() { for column in columns { column.card.isTarget = false } }
}
