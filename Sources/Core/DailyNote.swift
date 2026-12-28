import Foundation

/// Where the notes for days are and how they are laid out. Unless changed, as Reedlight does it: Daily/2026-12-28.md.
struct DailyStyle: Codable, Equatable {
    /// Empty for the top of the notes folder.
    var folder = "Daily"
    /// Can have folders in it: YYYY/MM/YYYY-MM-DD.
    var format = "YYYY-MM-DD"
    /// The path of the note that new ones start from, or empty for Ragstone's own.
    var template = ""
    var schedule = "## Schedule", tasks = "## Tasks", notes = "## Notes"

    /// Whether every day has a file of its own, which can be read back as that day.
    static func isUsable(_ format: String) -> Bool {
        let pattern = DatePattern(format), day = Day("2026-11-05")!, written = pattern.text(day)
        return pattern.day(written) == day && written.split(separator: "/", omittingEmptySubsequences: false).allSatisfy { (try? NoteIO.validName(String($0))) != nil }
    }
}

/// What is planned in a day's note, which has headings for the schedule, tasks and notes.
struct DailyNote {
    static var style = DailyStyle() { didSet { pattern = DatePattern(style.format) } }
    private(set) static var pattern = DatePattern(style.format)

    enum Section: CaseIterable {
        case schedule, tasks, notes
        /// As it is written, with its marks.
        var heading: String { switch self { case .schedule: style.schedule; case .tasks: style.tasks; case .notes: style.notes } }
        var name: String { heading.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces) }

        init?(_ name: String) {
            guard let found = Self.allCases.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) else { return nil }
            self = found
        }
    }

    /// Something at a time: "- [ ] 09:00–10:30 Torts", or without a box.
    struct Block: Equatable {
        var line: Int
        var time: TimeRange
        var title: String
        var task: TaskItem?
        /// The whole line as written.
        var raw = ""
    }

    private(set) var blocks: [Block] = []
    /// Tasks with no time.
    private(set) var tasks: [TaskItem] = []

    init(_ units: [UInt16], path: String) {
        let facts = NoteFacts(units)
        let known = Dictionary(uniqueKeysWithValues: facts.tasks.map { ($0.line, $0) })
        var section: Section?
        var headings = facts.headings[...]
        for (n, line) in BlockParser.parse(units).enumerated() {
            if let heading = headings.first, heading.line == n {
                headings.removeFirst()
                // A smaller heading inside the notes is still part of them.
                if let new = Section(heading.text) { section = new } else if section != .notes || heading.level < 3 { section = nil }
                continue
            }
            let task = known[n].map { TaskItem(path, $0) }
            guard task != nil || line.shape.kind == .bullet || line.shape.kind == .ordered else { continue }
            let text = task?.task.text ?? String(decoding: units[(line.start + line.shape.bodyStart)..<(line.start + line.shape.contentLength)], as: UTF16.self)
            // Notes can be written down with the time they were made, which is not a plan.
            if let (time, title) = Self.timed(text), !title.isEmpty, task != nil || section != .notes {
                let raw = String(decoding: units[line.start..<(line.start + line.shape.contentLength)], as: UTF16.self)
                blocks.append(Block(line: n, time: time, title: title, task: task, raw: raw))
            } else if let task, !task.fields.title.isEmpty { tasks.append(task) }
        }
        blocks.sort { ($0.time.start, $0.time.end, $0.line) < ($1.time.start, $1.time.end, $1.line) }
    }

    /// The time in a line of a day's note, at its start or after ⏰, and its other words.
    static func timed(_ text: String) -> (TimeRange, String)? {
        if let (range, rest) = TimeRange.leading(text) { return (range, TaskFields(rest).title) }
        let fields = TaskFields(text)
        return fields.time.flatMap { TimeRange.minutes($0) }.map { (TimeRange($0), fields.title) }
    }

    // MARK: Files

    static func path(_ day: Day) -> String { (style.folder.isEmpty ? "" : style.folder + "/") + pattern.text(day) + ".md" }

    /// The day a note is for, or nil if it is not a day's note.
    static func day(of path: String) -> Day? {
        let folder = style.folder.isEmpty ? "" : style.folder + "/"
        guard path.lowercased().hasPrefix(folder.lowercased()), path.lowercased().hasSuffix(".md") else { return nil }
        return pattern.day(String(path.dropFirst(folder.count).dropLast(3)))
    }

    /// A new note for a day, from this template or Ragstone's own.
    static func new(_ day: Day, from template: String? = nil) -> String {
        let own = "---\ndate: {{date}}\n---\n\n# {{day}}\n\n\(style.schedule)\n\n\(style.tasks)\n- [ ] \n\n\(style.notes)\n"
        let title = String(pattern.text(day).split(separator: "/").last ?? "")
        return Template.placed(Template.filled(template ?? own, title: title, day: day, days: pattern)).text
    }

    // MARK: Changing one

    /// The line for something typed: "9am-10:30am Torts" goes in the schedule, and the rest are tasks.
    static func line(for typed: String) -> (text: String, section: Section) {
        let typed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        if let (range, rest) = TimeRange.leading(typed, isTyped: true) { return ("- [ ] \(range.text) \(rest)", .schedule) }
        return ("- [ ] \(typed)", TaskFields(typed).time == nil ? .tasks : .schedule)
    }

    static func lineBreak(in units: [UInt16]) -> String { units.contains(U.cr) ? "\r\n" : "\n" }

    /// The line a section's heading is on, and the one after its last.
    static func range(of section: Section, in units: [UInt16], _ lines: [Line]) -> (heading: Int, end: Int)? {
        let headings = NoteFacts(units).headings
        guard let i = headings.firstIndex(where: { $0.text.caseInsensitiveCompare(section.name) == .orderedSame }) else { return nil }
        return (headings[i].line, headings[(i + 1)...].first { $0.level <= headings[i].level }?.line ?? lines.count)
    }

    /// What is written under Notes.
    static func notes(in units: [UInt16]) -> String {
        let lines = BlockParser.parse(units)
        guard let (heading, end) = range(of: .notes, in: units, lines), heading + 1 < end else { return "" }
        let upper = end < lines.count ? lines[end].start : units.count
        return String(decoding: units[lines[heading + 1].start..<upper], as: UTF16.self).trimmingCharacters(in: .newlines)
    }

    /// Adds lines at the end of a section, which is made if it is not there. An empty "- [ ]"
    /// waiting to be filled in is replaced.
    static func add(_ new: [String], to section: Section, in units: [UInt16]) -> TextEdit {
        let lines = BlockParser.parse(units), lineBreak = lineBreak(in: units), text = new.joined(separator: lineBreak)
        guard let (first, next) = Self.range(of: section, in: units, lines) else {
            let end = (units.lastIndex { !U.isSpace($0) } ?? -1) + 1
            let gap = end > 0 ? lineBreak + lineBreak : ""
            return TextEdit(range: NSRange(location: end, length: units.count - end), text: gap + section.heading + lineBreak + text + lineBreak)
        }
        let filled = ((first + 1)..<max(next, first + 1)).filter { lines[$0].shape.kind != .blank }
        if filled.count == 1 {
            let line = lines[filled[0]], raw = String(decoding: units[line.start..<(line.start + line.shape.contentLength)], as: UTF16.self)
            if raw.trimmingCharacters(in: .whitespaces).wholeMatch(of: #/[-*+]\s+\[\s\]/#) != nil {
                return TextEdit(range: NSRange(location: line.start, length: line.shape.contentLength), text: text)
            }
        }
        let last = lines[filled.last ?? first]
        return TextEdit(range: NSRange(location: last.start + last.shape.contentLength, length: 0), text: lineBreak + text)
    }

    /// Takes a task out, with anything listed under it. Nil if it is no longer there.
    static func take(_ task: NoteFacts.Task, from units: [UInt16]) -> (edit: TextEdit, lines: [String])? {
        TaskEditor.line(of: task, in: units).map { take(line: $0, from: units) }
    }

    /// As above, for the item on a line.
    static func take(line first: Int, from units: [UInt16]) -> (edit: TextEdit, lines: [String]) {
        let lines = BlockParser.parse(units), top = lines[first].shape
        var end = first + 1
        while end < lines.count {
            let shape = lines[end].shape
            guard shape.kind != .blank, shape.quoteDepth == top.quoteDepth, shape.indentColumns > top.indentColumns else { break }
            end += 1
        }
        let texts = lines[first..<end].map { line in
            // Without the quote marks and indent the first line had.
            let start = line.start + min(top.markerStart, line.shape.markerStart)
            return String(decoding: units[start..<(line.start + line.shape.contentLength)], as: UTF16.self)
        }
        let upper = end < lines.count ? lines[end].start : units.count
        return (TextEdit(range: NSRange(location: lines[first].start, length: upper - lines[first].start), text: ""), texts)
    }

    /// The tasks of an earlier day that are still to do and are not in this note already.
    func unfinished(from earlier: DailyNote) -> [TaskItem] {
        var known = Set((tasks + blocks.compactMap(\.task)).map { $0.fields.title.lowercased() })
        return earlier.tasks.filter { !$0.isClosed && known.insert($0.fields.title.lowercased()).inserted }
    }
}
