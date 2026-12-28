import Foundation

/// Something in the planner: a time block, or a task with no time.
struct PlanItem: Equatable {
    /// The note it is in, which for a task may be any note.
    var note: String
    var line: Int
    /// The line as written, to find something with no box again.
    var raw = ""
    var title: String
    var time: TimeRange?
    var task: TaskItem?
    /// The day it is planned for. For something overdue, that is not the day it is shown on.
    var day: Day

    /// Whether it is in a day's own note. If not, only its date can be changed here.
    var isOwn: Bool { DailyNote.day(of: note) != nil }
    var isClosed: Bool { task?.isClosed == true }

    init(_ block: DailyNote.Block, _ note: String, _ day: Day) {
        (self.note, line, raw, title, time, task, self.day) = (note, block.line, block.raw, block.title, block.time, block.task, day)
    }

    init(_ task: TaskItem, _ day: Day) {
        (note, line, title, self.task, self.day) = (task.note, task.task.line, task.fields.title, task, day)
    }

    /// Its line now, or nil if it has gone.
    func line(in units: [UInt16]) -> Int? {
        if let task { return TaskEditor.line(of: task.task, in: units) }
        let same = BlockParser.parse(units).enumerated().filter { String(decoding: units[$1.start..<($1.start + $1.shape.contentLength)], as: UTF16.self) == raw }.map(\.offset)
        return same.contains(line) ? line : same.count == 1 ? same[0] : nil
    }
}

/// Where something is moved to in the planner.
struct PlanDrop: Equatable {
    enum Time: Equatable {
        case same, none
        /// Minutes from midnight. A block stays as long as it was.
        case at(Int)
    }
    struct Beside: Equatable { var item: PlanItem; var isAfter: Bool }

    var day: Day
    var time = Time.same
    /// The task to put it before or after. Otherwise it goes last.
    var beside: Beside?
}

/// Moving things within a day's note, and from one to another.
extension DailyNote {
    private static let parts = try! NSRegularExpression(pattern: #"^((?:\s*>)*\s*(?:[-*+]|\d+[.)])\s+)(\[.\](?:\s+|$))?(.*)$"#)

    /// A line with a new time in place of any it had. With none it becomes a task, so that it is still in the plan.
    static func retimed(_ raw: String, _ time: TimeRange?) -> String {
        let all = raw as NSString
        guard let match = parts.firstMatch(in: raw, range: NSRange(location: 0, length: all.length)) else { return raw }
        let box = match.range(at: 2).location == NSNotFound ? nil : all.substring(with: match.range(at: 2))
        var text = all.substring(with: match.range(at: 3))
        if let (_, rest) = TimeRange.leading(text) { text = rest }
        text = text.replacingOccurrences(of: #"\s*(?:⏰\uFE0F?\s*\d{1,2}:\d{2}|[\[(]\s*(?i:time)\s*::[^\])]*[\])])"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"((?:📅|🗓|(?i:due)\s*::)\uFE0F?\s*\d{4}-\d{2}-\d{2})[ T]\d{1,2}:\d{2}"#, with: "$1", options: .regularExpression)
        let mark = box.map { $0.hasSuffix(" ") ? $0 : $0 + " " } ?? (time == nil ? "[ ] " : "")
        return all.substring(with: match.range(at: 1)) + mark + (time.map { $0.text + " " } ?? "") + text.trimmingCharacters(in: .whitespaces)
    }

    /// The note with an item's time changed.
    static func retime(_ item: PlanItem, _ time: TimeRange, in units: [UInt16]) -> TextEdit? {
        guard let n = item.line(in: units) else { return nil }
        let line = BlockParser.parse(units)[n], range = NSRange(location: line.start, length: line.shape.contentLength)
        let raw = String(decoding: units[range.lowerBound..<range.upperBound], as: UTF16.self), new = retimed(raw, time)
        return new == raw ? nil : TextEdit(range: range, text: new)
    }

    /// Takes an item out of its note, with what is under it. Gives its lines as they will be. Nil if it has gone.
    static func take(_ item: PlanItem, for time: PlanDrop.Time, from units: [UInt16]) -> (edit: TextEdit, lines: [String])? {
        guard let n = item.line(in: units) else { return nil }
        var (edit, lines) = take(line: n, from: units)
        switch time {
        case .same: break
        case .none: lines[0] = retimed(lines[0], nil)
        case .at(let minute):
            let start = min(max(minute, 0), TimeRange.last - TimeRange.step), length = item.time.map { max($0.end - $0.start, TimeRange.step) } ?? TimeRange.usual
            lines[0] = retimed(lines[0], TimeRange(start, min(start + length, TimeRange.last)))
        }
        return (edit, lines)
    }

    /// Puts lines beside another item, or last in the section they belong to.
    static func put(_ new: [String], _ beside: PlanDrop.Beside?, in units: [UInt16], lineBreak: String? = nil) -> TextEdit {
        if let beside, let n = beside.item.line(in: units) {
            let lines = BlockParser.parse(units), line = lines[n], lineBreak = lineBreak ?? Self.lineBreak(in: units)
            // As far in as the item it goes beside, so that neither ends up under the other.
            let lead = String(decoding: units[line.start..<(line.start + line.shape.markerStart)], as: UTF16.self)
            let text = new.map { lead + $0 }.joined(separator: lineBreak)
            if !beside.isAfter { return TextEdit(range: NSRange(location: line.start, length: 0), text: text + lineBreak) }
            let under = take(line: n, from: units).edit.range, end = under.upperBound
            let isLast = end == units.count && units.last != U.lf
            return TextEdit(range: NSRange(location: end, length: 0), text: isLast ? lineBreak + text : text + lineBreak)
        }
        let raw = new.first ?? "", all = raw as NSString
        let body = parts.firstMatch(in: raw, range: NSRange(location: 0, length: all.length)).map { all.substring(with: $0.range(at: 3)) } ?? raw
        return add(new, to: timed(body) == nil ? .tasks : .schedule, in: units)
    }

    /// Moves an item within its note. Nil if there is nothing to change.
    static func move(_ item: PlanItem, _ drop: PlanDrop, in units: [UInt16]) -> TextEdit? {
        guard let n = item.line(in: units), let (edit, lines) = take(item, for: drop.time, from: units) else { return nil }
        // Something dropped on itself stays where it is.
        if let beside = drop.beside, beside.item.line(in: units) == n { return nil }
        if drop.beside == nil, lines == take(line: n, from: units).lines { return nil }
        let rest = TextEdit.apply([edit], to: units)
        return .between(units, TextEdit.apply([put(lines, drop.beside, in: rest, lineBreak: lineBreak(in: units))], to: rest))
    }
}
