import Foundation

/// The kind of value a property holds, which decides how it is shown and typed.
enum PropertyKind: String, CaseIterable {
    case text, list, number, checkbox, date

    init(_ value: Property.Value) {
        self = switch value {
        case .empty, .text: .text
        case .list: .list
        case .number: .number
        case .checkbox: .checkbox
        case .date: .date
        }
    }

    var name: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .text: "text.alignleft"
        case .list: "list.bullet"
        case .number: "number"
        case .checkbox: "checkmark.square"
        case .date: "calendar"
        }
    }

    /// What a new property of this kind starts with.
    var start: Property.Value {
        switch self {
        case .list: .list([])
        case .checkbox: .checkbox(false)
        default: .empty
        }
    }

    /// The value as this kind, keeping what it can: "a, b" becomes a list of two, and a list becomes "a, b".
    func converted(_ value: Property.Value) -> Property.Value {
        let items: [String] = if case .list(let list) = value { list } else { value.typed.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
        switch self {
        case .list: return .list(items)
        case .text: return items.isEmpty ? .empty : .text({ if case .list = value { items.joined(separator: ", ") } else { value.typed } }())
        case .checkbox: return .checkbox(["true", "yes", "y", "1", "x", "done"].contains(items.first?.lowercased() ?? ""))
        case .number, .date: return items.count == 1 ? read(items[0]) ?? .empty : .empty
        }
    }

    /// What was typed, as a value of this kind. Nil if it is not one.
    func read(_ typed: String, today: Day = .today()) -> Property.Value? {
        let typed = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return .empty }
        switch self {
        case .number: return Double(typed).flatMap { $0.isFinite ? .number($0) : nil }
        case .date:
            if case .date = PropertyParser.scalar(typed) { return .date(typed) }
            return Self.day(typed, today).map { .date($0.text) }
        case .checkbox, .list: return converted(.text(typed))
        case .text: return .text(typed)
        }
    }

    /// Reads "28/12/2026", "28 Dec 2026", "28 december", "today" and the like. The day comes first, as in Australia.
    private static func day(_ typed: String, _ today: Day) -> Day? {
        switch typed.lowercased() {
        case "today": return today
        case "tomorrow": return today + 1
        case "yesterday": return today + -1
        default: break
        }
        let parts = typed.lowercased().split { " /.-,".contains($0) }.map(String.init), year = String(today.text.prefix(4))
        guard (2...3).contains(parts.count), let day = Int(parts[0]) else { return nil }
        let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        guard let month = Int(parts[1]) ?? months.firstIndex(where: { parts[1].hasPrefix($0) }).map({ $0 + 1 }) else { return nil }
        let written = parts.count == 3 ? parts[2] : year
        guard let full = Int(written.count == 2 ? "20" + written : written) else { return nil }
        return Day(String(format: "%04d-%02d-%02d", full, month, day))
    }

    /// The kind a new name suggests, as in Reedlight.
    static func guess(_ name: String) -> PropertyKind {
        let words = Set(name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        func has(_ list: String) -> Bool { !words.isDisjoint(with: list.split(separator: " ").map(String.init)) }
        if has("date due deadline created modified updated day when start end") { return .date }
        if has("tags aliases topics authors cases categories keywords links related people sources") { return .list }
        if has("count number pages words weight score mark marks grade rating year priority week") { return .number }
        if has("done draft complete completed published archived read reviewed is has") { return .checkbox }
        return .text
    }
}

extension Property.Value {
    /// As it is typed in a field.
    var typed: String {
        switch self {
        case .empty: ""
        case .text(let s), .date(let s): s
        case .number(let n): n == n.rounded() && abs(n) < 1e15 ? String(Int(n)) : String(n)
        case .checkbox(let on): String(on)
        case .list(let items): items.joined(separator: ", ")
        }
    }
}
