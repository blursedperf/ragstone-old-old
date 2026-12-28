import Foundation

/// What a property or an expression comes to.
enum DataValue: Equatable {
    case none, flag(Bool), number(Double), text(String), time(Date), list([DataValue])

    init(_ value: Property.Value) {
        self = switch value {
        case .empty: .none
        case .text(let s), .date(let s): .text(s)
        case .number(let n): .number(n)
        case .checkbox(let on): .flag(on)
        case .list(let items): .list(items.map(DataValue.text))
        }
    }

    /// Nothing, no text, or a list of nothing.
    var isEmpty: Bool {
        switch self {
        case .none, .text(""): true
        case .list(let items): items.isEmpty
        default: false
        }
    }

    var isTrue: Bool { !isEmpty && self != .flag(false) && self != .number(0) }

    /// As a cell or a group's heading shows it.
    var text: String {
        switch self {
        case .none: ""
        case .flag(let on): String(on)
        case .number(let n): Property.Value.number(n).typed
        case .text(let s): s
        case .time(let date): Day.today(date).text
        case .list(let items): items.map(\.text).joined(separator: ", ")
        }
    }

    var number: Double? {
        switch self {
        case .number(let n): n
        case .flag(let on): on ? 1 : 0
        case .text(let s): Double(s.trimmingCharacters(in: .whitespaces)).flatMap { $0.isFinite ? $0 : nil }
        default: nil
        }
    }

    /// A time, or text such as 2026-12-28 or 2026-12-28T14:30.
    var date: Date? {
        switch self {
        case .time(let date): return date
        case .text(let s):
            let u = Array(s.utf8)
            func digits(_ from: Int, _ count: Int) -> Int? {
                guard from + count <= u.count else { return nil }
                return u[from..<(from + count)].reduce(0) { n, c in n.flatMap { (48...57).contains(c) ? $0 * 10 + Int(c) - 48 : nil } }
            }
            guard u.count >= 10, u.count <= 19, u[4] == 45, u[7] == 45, let y = digits(0, 4), let m = digits(5, 2), let d = digits(8, 2), (1...12).contains(m), (1...31).contains(d) else { return nil }
            var parts = DateComponents(year: y, month: m, day: d)
            if u.count > 10 {
                guard u.count == 16 || u.count == 19, u[10] == 84 || u[10] == 32, u[13] == 58, let h = digits(11, 2), let min = digits(14, 2), h < 24, min < 60 else { return nil }
                (parts.hour, parts.minute) = (h, min)
                if u.count == 19 { parts.second = digits(17, 2) }
            }
            return Self.calendar.date(from: parts)
        default: return nil
        }
    }

    static let calendar = Calendar(identifier: .gregorian)

    // MARK: Comparing

    /// Numbers as numbers, dates as dates, and text as people order it: Week 2 comes before Week 10.
    static func compare(_ a: DataValue, _ b: DataValue) -> ComparisonResult {
        func order<T: Comparable>(_ a: T, _ b: T) -> ComparisonResult { a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame }
        switch (a, b) {
        case (.number(let a), .number(let b)): return order(a, b)
        case (.flag(let a), .flag(let b)): return order(a ? 1 : 0, b ? 1 : 0)
        case (.number(let n), .text): if let other = b.number { return order(n, other) }
        case (.text, .number(let n)): if let other = a.number { return order(other, n) }
        default: if let a = a.date, let b = b.date { return order(a, b) }
        }
        return compare(a.text, b.text)
    }

    static func compare(_ a: String, _ b: String) -> ComparisonResult {
        a.compare(b, options: [.numeric, .caseInsensitive, .diacriticInsensitive], locale: .current)
    }

    func equals(_ other: DataValue) -> Bool {
        if isEmpty || other.isEmpty { return isEmpty && other.isEmpty }
        switch (self, other) {
        case (.list(let a), .list(let b)): return a.count == b.count && zip(a, b).allSatisfy { $0.equals($1) }
        case (.list, _), (_, .list): return false
        case (.text(let a), .text(let b)):
            if a.lowercased() == b.lowercased() { return true }
            // "[[Torts/Duty]]" is "Duty", as it reads.
            return a.hasPrefix("[[") != b.hasPrefix("[[") && Self.linkName(a) == Self.linkName(b)
        default: return Self.compare(self, other) == .orderedSame
        }
    }

    /// Whether a list has it, or text has it somewhere.
    func contains(_ other: DataValue) -> Bool {
        guard case .list(let items) = self else { return text.range(of: other.text, options: .caseInsensitive) != nil || other.text.isEmpty }
        return items.contains { item in
            if item.equals(other) { return true }
            if case .text(let name) = other, case .text(let s) = item { return Self.linkName(s) == name.lowercased() }
            return false
        }
    }

    /// "[[Torts/Duty|duty]]" is "duty": the note's name in lower case. Other text is only in lower case.
    static func linkName(_ s: String) -> String {
        let s = s.trimmingCharacters(in: .whitespaces)
        let target = s.hasPrefix("[[") ? s.dropFirst(2).prefix { !"]|#".contains($0) } : s[...]
        let name = FolderMap.name(String(target))
        return (name.hasSuffix(".md") ? String(name.dropLast(3)) : name).trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// "[[Torts/Duty|duty of care]]" reads "duty of care", and "[[Torts/Duty]]" reads "Duty".
    static func shown(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard t.hasPrefix("[["), t.hasSuffix("]]"), !t.dropFirst(2).dropLast(2).contains("]") else { return s }
        let inside = t.dropFirst(2).dropLast(2)
        if let bar = inside.firstIndex(of: "|") { return String(inside[inside.index(after: bar)...]) }
        return FolderMap.name(String(inside.prefix { $0 != "#" }))
    }
}

extension DataValue {
    /// As a note's property. Text such as 2026-12-28 is a date.
    var property: Property.Value {
        switch self {
        case .none: return .empty
        case .flag(let on): return .checkbox(on)
        case .number(let n): return .number(n)
        case .text(let s):
            if s.isEmpty { return .empty }
            if case .date(let day) = PropertyParser.scalar(s) { return .date(day) }
            return .text(s)
        case .time(let date): return .date(Day.today(date).text)
        case .list(let items): return .list(items.map(\.text))
        }
    }
}
