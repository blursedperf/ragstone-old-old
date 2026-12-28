import Foundation

enum TaskPriority: Int, CaseIterable, Comparable {
    case lowest, low, normal, medium, high, highest

    var name: String { ["lowest", "low", "normal", "medium", "high", "highest"][rawValue] }
    /// Nothing is written for normal.
    var symbol: String { ["⏬", "🔽", "", "🔼", "⏫", "🔺"][rawValue] }

    init?(name: String) {
        let name = ["urgent": "highest", "none": "normal"][name.lowercased()] ?? name.lowercased()
        guard let hit = Self.allCases.first(where: { $0.name == name }) else { return nil }
        self = hit
    }

    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// What is written in a task beside its words, in either of the two ways in common use:
/// 📅 2026-12-28 ⏰ 14:30 ⏫, or [due:: 2026-12-28T14:30] [priority:: high].
struct TaskFields: Equatable {
    /// The task without its dates and priority.
    private(set) var text: String
    private(set) var due, scheduled, start, done: Day?
    /// 14:30
    private(set) var time: String?
    private(set) var priority = TaskPriority.normal
    private(set) var tags: [String] = []

    private static let date = #"(\d{4}-\d{2}-\d{2})"#, clock = #"(\d{1,2}:\d{2})"#
    private static let field = try! NSRegularExpression(pattern: [
        #"(?:📅|🗓)\uFE0F?\s*\#(date)(?:[ T]\#(clock))?"#,
        #"(⏳|🛫|✅|❌|➕)\uFE0F?\s*\#(date)"#,
        #"⏰\uFE0F?\s*\#(clock)"#,
        #"([🔺⏫🔼🔽⏬])\uFE0F?"#,
        #"[\[(]\s*([A-Za-z][\w-]*)\s*::\s*([^\])]*?)\s*[\])]"#,
    ].joined(separator: "|"))
    private static let tag = try! NSRegularExpression(pattern: #"(?:^|(?<=\s))#([\p{L}\p{N}_/-]*\p{L}[\p{L}\p{N}_/-]*)"#)

    init(_ raw: String) {
        text = raw
        // Most tasks have none of this, and there may be very many.
        if raw.utf8.contains(where: { $0 >= 128 }) || raw.contains("::") {
            let all = raw as NSString, rest = NSMutableString(string: raw)
            for match in Self.field.matches(in: raw, range: NSRange(location: 0, length: all.length)).reversed() {
                let part = { (n: Int) -> String? in match.range(at: n).location == NSNotFound ? nil : all.substring(with: match.range(at: n)) }
                if read(part) { rest.replaceCharacters(in: match.range, with: " ") }
            }
            text = rest.components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: " ")
        }
        if raw.contains("#") {
            tags = Self.tag.matches(in: text, range: NSRange(location: 0, length: text.utf16.count)).map { (text as NSString).substring(with: $0.range(at: 1)) }
        }
    }

    /// Returns false to leave something in the text: a field of another kind, or a date that is not one.
    private mutating func read(_ part: (Int) -> String?) -> Bool {
        if let date = part(1) { return readDue(date, part(2)) }
        if let symbol = part(3) {
            guard let day = Day(part(4)!) else { return false }
            switch symbol {
            case "⏳": scheduled = day
            case "🛫": start = day
            case "✅": done = day
            default: break
            }
            return true
        }
        if let time = part(5) { return readTime(time) }
        if let symbol = part(6) { priority = TaskPriority.allCases.first { $0.symbol == symbol } ?? .normal; return true }
        guard let name = part(7)?.lowercased(), let value = part(8) else { return false }
        switch name {
        case "due":
            let parts = value.split(maxSplits: 1) { $0 == "T" || $0 == " " }.map(String.init)
            return !parts.isEmpty && readDue(parts[0], parts.count > 1 ? parts[1] : nil)
        case "time": return readTime(value)
        case "priority":
            guard let new = TaskPriority(name: value) else { return false }
            priority = new
        case "scheduled", "start", "done", "completion":
            guard let day = Day(value) else { return false }
            if name == "scheduled" { scheduled = day } else if name == "start" { start = day } else { done = day }
        default: return false
        }
        return true
    }

    private mutating func readDue(_ date: String, _ time: String?) -> Bool {
        guard let day = Day(date) else { return false }
        if let time, !readTime(time) { return false }
        due = day
        return true
    }

    private mutating func readTime(_ text: String) -> Bool {
        let parts = text.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { return false }
        time = String(format: "%02d:%02d", parts[0], parts[1])
        return true
    }

    /// The words as they read, without Markdown marks or tags.
    var title: String {
        let bare = Self.tag.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: text.utf16.count), withTemplate: "")
        let units = Array(bare.utf16), styles = InlineParser.styles(for: units)
        let shown = String(decoding: units.indices.lazy.filter { !styles[$0].contains(.syntax) }.map { units[$0] }, as: UTF16.self)
        return shown.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

enum TaskChange: Equatable {
    /// Checks a task off or opens it again. `stamp` is the day to write on a task that is now done.
    case toggle(stamp: Day?)
    case mark(Character, stamp: Day?)
    /// Nil clears the date and its time.
    case due(Day?)
    case priority(TaskPriority)
    /// Moves what is due or scheduled on one day to another.
    case day(from: Day, to: Day)
}

/// Rewrites a line that holds a task, keeping to the way its fields are already written.
enum TaskLine {
    /// Where the mark is, from the start of the line. Nil if the line is not a task. Any one
    /// character counts, though the editor only draws a box for those with an agreed meaning.
    static func markOffset(_ u: [UInt16], _ line: Line) -> Int? {
        let s = line.shape
        if case .task = s.kind { return s.bodyStart - 3 }
        guard s.kind == .bullet || s.kind == .ordered else { return nil }
        let body = u[(line.start + s.bodyStart)..<(line.start + s.contentLength)], at = body.startIndex
        guard body.count >= 3, body[at] == U.lbracket, body[at + 2] == U.rbracket, body.count == 3 || U.isBlank(body[at + 3]) else { return nil }
        return s.bodyStart + 1
    }

    /// `raw` has no line break. Nil if it is not a task.
    static func changed(_ raw: String, _ change: TaskChange) -> String? {
        let units = Array(raw.utf16)
        guard let line = BlockParser.parse(units).first, let at = markOffset(units, line) else { return nil }
        switch change {
        case .toggle(let stamp):
            let isClosed = TaskState(units[at])?.isClosed == true
            return marked(units, at, isClosed ? " " : "x", stamp)
        case .mark(let mark, let stamp): return marked(units, at, mark, stamp)
        case .due(let day): return due(raw, day)
        case .day(let old, let new):
            return raw.replacingOccurrences(of: #"((?:📅|🗓|⏳)\uFE0F?\s*|[\[(]\s*(?i:due|scheduled)\s*::\s*)"# + old.text, with: "$1" + new.text, options: .regularExpression)
        case .priority(let priority):
            let hasField = raw.contains(#/[\[(]\s*priority\s*::/#.ignoresCase())
            let isField = hasField || !has("🔺⏫🔼🔽⏬", raw) && usesFields(raw)
            let rest = trimmed(removing(#"[🔺⏫🔼🔽⏬]\uFE0F?"#, named("priority"), from: raw))
            return priority == .normal ? rest : rest + (isField ? " [priority:: \(priority.name)]" : " " + priority.symbol)
        }
    }

    static func new(_ text: String, due: Day?) -> String {
        "- [ ] " + text.trimmingCharacters(in: .whitespacesAndNewlines) + (due.map { " 📅 \($0.text)" } ?? "")
    }

    private static func marked(_ units: [UInt16], _ at: Int, _ mark: Character, _ stamp: Day?) -> String {
        var units = units
        units.replaceSubrange(at...at, with: Array(String(mark).utf16))
        let raw = String(decoding: units, as: UTF16.self)
        let isDone = mark == "x" || mark == "X"
        // The day it was done goes when it is no longer done, or is done again.
        if isDone, stamp == nil { return raw }
        let rest = removing(#"✅\uFE0F?\s*\d{4}-\d{2}-\d{2}"#, named("completion|done"), from: raw)
        guard isDone, let stamp else { return rest }
        return trimmed(rest) + (usesFields(raw) ? " [completion:: \(stamp.text)]" : " ✅ \(stamp.text)")
    }

    private static func due(_ raw: String, _ day: Day?) -> String {
        let time = TaskFields(raw).time
        let isField = raw.contains(#/[\[(]\s*due\s*::/#.ignoresCase()) || !has("📅🗓", raw) && usesFields(raw)
        let rest = trimmed(removing(#"(?:📅|🗓)\uFE0F?\s*\d{4}-\d{2}-\d{2}(?:[ T]\d{1,2}:\d{2})?"#, #"⏰\uFE0F?\s*\d{1,2}:\d{2}"#, named("due|time"), from: raw))
        guard let day else { return rest }
        if isField { return rest + " [due:: \(day.text)\(time.map { "T" + $0 } ?? "")]" }
        return rest + " 📅 \(day.text)" + (time.map { " ⏰ " + $0 } ?? "")
    }

    // MARK: Parts of a line

    private static func has(_ symbols: String, _ raw: String) -> Bool {
        raw.unicodeScalars.contains { symbols.unicodeScalars.contains($0) }
    }

    /// Whether a line has fields in brackets and none written with symbols.
    private static func usesFields(_ raw: String) -> Bool {
        raw.contains(#/[\[(]\s*(due|time|priority|scheduled|start|completion|done|created|cancelled)\s*::/#.ignoresCase())
            && !has("📅🗓⏳🛫✅❌➕⏰🔺⏫🔼🔽⏬", raw)
    }

    private static func named(_ names: String) -> String { #"[\[(]\s*(?i:\#(names))\s*::[^\])]*[\])]"# }

    private static func removing(_ patterns: String..., from raw: String) -> String {
        raw.replacingOccurrences(of: #"\s*(?:"# + patterns.joined(separator: "|") + ")", with: "", options: .regularExpression)
    }

    private static func trimmed(_ text: String) -> String {
        var text = text
        while text.last?.isWhitespace == true { text.removeLast() }
        return text
    }
}
