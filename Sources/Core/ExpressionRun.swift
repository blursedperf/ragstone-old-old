import Foundation

/// Works expressions out for one note. Names it does not have are empty, not mistakes.
final class ExpressionRun {
    let row: DataRow
    private let formulas: [String: String]
    /// Each formula is worked out once for a note.
    private var known: [String: DataValue] = [:]
    private var running: Set<String> = []
    /// A file from elsewhere can't hold the app up for long: there is a limit to the steps for one note.
    private var steps = 0
    private static let mostSteps = 20_000, longest = 100_000

    init(_ row: DataRow, formulas: [String: String] = [:]) { (self.row, self.formulas) = (row, formulas) }

    func value(_ text: String) throws -> DataValue { try value(Expression.read(text)) }
    func holds(_ text: String) throws -> Bool { try value(text).isTrue }

    func formula(_ name: String, _ at: Int = 0) throws -> DataValue {
        if let value = known[name] { return value }
        guard let text = formulas[name] else { throw ExpressionError("There is no formula called “\(name)”", at) }
        guard running.insert(name).inserted else { throw ExpressionError("The formula “\(name)” uses itself", at) }
        defer { running.remove(name) }
        let value = try value(text)
        known[name] = value
        return value
    }

    private func value(_ tree: Expression) throws -> DataValue {
        steps += 1
        guard steps < Self.mostSteps else { throw ExpressionError("It takes too long to work out") }
        switch tree {
        case .value(let value): return value
        case .list(let items): return .list(try items.map(value))
        case .name(let name, _): return row.properties[name] ?? .none
        case .member(.name("file", _), let name, _): return row.file(name)
        case .member(.name("note", _), let name, _): return row.properties[name] ?? .none
        case .member(.name("formula", _), let name, let at): return try formula(name, at)
        case .member(let of, let name, let at):
            guard let found = Self.part(name, of: try value(of)) else { throw ExpressionError("“\(name)” is not something a value has", at) }
            return found
        case .index(.name("note", _), let key), .index(.member(.name("file", _), "properties", _), let key): return row.properties[try value(key).text] ?? .none
        case .index(.name("file", _), let key): return row.file(try value(key).text)
        case .index(.name("formula", _), let key): return try formula(value(key).text)
        case .index(let of, let key):
            guard case .list(let items) = try value(of), let n = try value(key).number, n >= 0, n < Double(items.count) else { return .none }
            return items[Int(n)]
        case .call(.member(.name("file", _), let name, let at), let given, _):
            guard let found = file(name, try given.map(value)) else { throw ExpressionError("“\(name)” is not something a file does", at) }
            return found
        case .call(.member(let of, let name, let at), let given, _):
            guard let found = Self.method(name, of: try value(of), try given.map(value)) else { throw ExpressionError("“\(name)” is not something a value does", at) }
            return found
        case .call(.name(let name, let at), let given, _):
            guard let found = try function(name, given) else { throw ExpressionError("There is no function called “\(name)”", at) }
            return found
        case .call(_, _, let at): throw ExpressionError("This is not a function", at)
        case .not(let of): return .flag(!(try value(of).isTrue))
        case .minus(let of): return try value(of).number.map { .number(-$0) } ?? .none
        case .pair("&&", let a, let b): return .flag(try value(a).isTrue && value(b).isTrue)
        case .pair("||", let a, let b): return .flag(try value(a).isTrue || value(b).isTrue)
        case .pair(let mark, let a, let b): return try Self.pair(mark, value(a), value(b))
        }
    }

    // MARK: Operators

    private static func pair(_ mark: String, _ a: DataValue, _ b: DataValue) throws -> DataValue {
        let isPart = a.isEmpty || b.isEmpty
        switch mark {
        case "==": return .flag(a.equals(b))
        case "!=": return .flag(!a.equals(b))
        case ">": return .flag(!isPart && DataValue.compare(a, b) == .orderedDescending)
        case "<": return .flag(!isPart && DataValue.compare(a, b) == .orderedAscending)
        case ">=": return .flag(!isPart && DataValue.compare(a, b) != .orderedAscending)
        case "<=": return .flag(!isPart && DataValue.compare(a, b) != .orderedDescending)
        case "+", "-":
            let hasText = [a, b].contains { if case .text = $0 { true } else { false } }, isPlus = mark == "+"
            // A sum with something a note lacks has no value, rather than counting it as 0.
            if isPart { return isPlus && hasText ? try joined(a, b) : .none }
            if let date = a.date {
                if case .text(let s) = b, let moved = shift(date, by: s, isPlus ? 1 : -1) { return .time(moved) }
                if !isPlus, let other = b.date { return .number(((date.timeIntervalSince(other)) * 1000).rounded()) }
            }
            if isPlus, hasText { return try joined(a, b) }
            return number(a, b) { isPlus ? $0 + $1 : $0 - $1 }
        case "*": return number(a, b, *)
        case "/": return number(a, b, /)
        default: return number(a, b) { $0.truncatingRemainder(dividingBy: $1) }
        }
    }

    private static func number(_ a: DataValue, _ b: DataValue, _ work: (Double, Double) -> Double) -> DataValue {
        guard !a.isEmpty, !b.isEmpty, let a = a.number, let b = b.number else { return .none }
        let n = work(a, b)
        return n.isFinite ? .number(n) : .none
    }

    private static func joined(_ a: DataValue, _ b: DataValue) throws -> DataValue {
        let text = a.text + b.text
        guard text.utf8.count < longest else { throw ExpressionError("It makes text that is too long") }
        return .text(text)
    }

    /// Moves a date by "1 week", "3d" or "2 months". Nil if it is none of those.
    private static func shift(_ date: Date, by text: String, _ sign: Int) -> Date? {
        // Without a pattern, which is slow to make for every note.
        let text = text.trimmingCharacters(in: .whitespaces), digits = text.prefix { $0 == "-" || $0.isNumber }
        guard digits.count < 8, let n = Int(digits) else { return nil }
        let word = text.dropFirst(digits.count).drop { $0 == " " }, unit = word == "M" ? "month" : word.lowercased()
        let (part, by): (Calendar.Component, Int) = switch unit {
        case "y", "yr", "yrs", "year", "years": (.year, n)
        case "mo", "month", "months": (.month, n)
        case "w", "wk", "wks", "week", "weeks": (.day, 7 * n)
        case "d", "day", "days": (.day, n)
        case "h", "hr", "hrs", "hour", "hours": (.hour, n)
        case "m", "min", "mins", "minute", "minutes": (.minute, n)
        case "s", "sec", "secs", "second", "seconds": (.second, n)
        default: (.era, 0)
        }
        return part == .era ? nil : DataValue.calendar.date(byAdding: part, value: sign * by, to: date)
    }

    // MARK: Names

    private func function(_ name: String, _ given: [Expression]) throws -> DataValue? {
        if name == "if" {
            guard given.count >= 2 else { throw ExpressionError("“if” needs a test and a value") }
            return try value(given[0]).isTrue ? value(given[1]) : given.count > 2 ? value(given[2]) : DataValue.none
        }
        let given = try given.map(value), first = given.first ?? .none
        switch name {
        case "today": return .time(DataValue.calendar.startOfDay(for: Date()))
        case "now": return .time(Date())
        case "date": return first.date.map { .time($0) } ?? DataValue.none
        case "number": return first.number.map { .number($0) } ?? DataValue.none
        case "list": if given.count == 1, case .list = first { return first } else { return .list(given) }
        case "max": return given.compactMap(\.number).max().map { .number($0) } ?? DataValue.none
        case "min": return given.compactMap(\.number).min().map { .number($0) } ?? DataValue.none
        default: return nil
        }
    }

    private func file(_ name: String, _ given: [DataValue]) -> DataValue? {
        let first = given.first?.text ?? ""
        switch name {
        case "inFolder":
            let want = first.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased(), have = row.folder.lowercased()
            return .flag(want.isEmpty || have == want || have.hasPrefix(want + "/"))
        case "hasTag":
            return .flag(given.contains { tag in
                let want = tag.text.drop { $0 == "#" }.lowercased()
                return row.tags.contains { $0.lowercased() == want || $0.lowercased().hasPrefix(want + "/") }
            })
        case "hasProperty": return .flag(row.properties[first] != nil)
        case "hasLink": return .flag(row.links.contains { DataValue.linkName($0) == DataValue.linkName(first) })
        default: return nil
        }
    }

    private static func part(_ name: String, of value: DataValue) -> DataValue? {
        func date(_ part: Calendar.Component) -> DataValue { value.date.map { .number(Double(DataValue.calendar.component(part, from: $0))) } ?? .none }
        switch name {
        case "length": if case .list(let items) = value { return .number(Double(items.count)) } else { return .number(Double(value.text.count)) }
        case "year": return date(.year)
        case "month": return date(.month)
        case "day": return date(.day)
        default: return nil
        }
    }

    private static func method(_ name: String, of value: DataValue, _ given: [DataValue]) -> DataValue? {
        let first = given.first ?? .none, places = min(max(Int(first.number ?? 0), 0), 10)
        switch name {
        case "contains": return .flag(value.contains(first))
        case "containsAny": return .flag(given.contains(where: value.contains))
        case "containsAll": return .flag(given.allSatisfy(value.contains))
        case "startsWith": return .flag(value.text.lowercased().hasPrefix(first.text.lowercased()))
        case "endsWith": return .flag(value.text.lowercased().hasSuffix(first.text.lowercased()))
        case "isEmpty": return .flag(value.isEmpty)
        case "lower": return .text(value.text.lowercased())
        case "upper": return .text(value.text.uppercased())
        case "trim": return .text(value.text.trimmingCharacters(in: .whitespacesAndNewlines))
        case "toString": return .text(value.text)
        case "round": return value.number.map { let by = pow(10, Double(places)); return .number(($0 * by).rounded() / by) } ?? DataValue.none
        case "toFixed": return value.number.map { .text(String(format: "%.\(places)f", $0)) } ?? DataValue.none
        case "date": return value.date.map { .time(DataValue.calendar.startOfDay(for: $0)) } ?? DataValue.none
        default: return nil
        }
    }
}
