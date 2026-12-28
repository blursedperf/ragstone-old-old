import Foundation

/// A way of writing dates, as in Reedlight: "D MMMM YYYY" is 28 December 2026. The names are always in English,
/// because they are written in notes and in the names of files.
struct DatePattern {
    static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    static let days = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    private static let names = ["YYYY", "YY", "MMMM", "MMM", "MM", "M", "dddd", "ddd", "DD", "D", "HH", "H", "mm", "ss"]

    private enum Part { case text(String), token(String) }

    let text: String
    private let parts: [Part]
    private let reader: NSRegularExpression?

    init(_ text: String) {
        self.text = text
        var parts: [Part] = [], rest = text[...]
        while let first = rest.first {
            if let name = Self.names.first(where: { rest.hasPrefix($0) }) {
                parts.append(.token(name))
                rest = rest.dropFirst(name.count)
            } else {
                if case .text(let before)? = parts.last { parts[parts.count - 1] = .text(before + String(first)) } else { parts.append(.text(String(first))) }
                rest = rest.dropFirst()
            }
        }
        self.parts = parts
        let pattern = parts.map { part in
            switch part {
            case .text(let s): NSRegularExpression.escapedPattern(for: s)
            case .token(let name) where name.count > 2 && name != "YYYY": "([A-Za-z]+)"
            case .token(let name): name == "YYYY" ? "([0-9]{4})" : name.count == 2 ? "([0-9]{2})" : "([0-9]{1,2})"
            }
        }.joined()
        reader = try? NSRegularExpression(pattern: "^" + pattern + "$", options: .caseInsensitive)
    }

    /// `time` is in seconds since midnight. Without one, the letters for times are left as they are.
    func text(_ day: Day, time: Int? = nil) -> String {
        let date = day.text.split(separator: "-").map(String.init), month = Self.months[Int(date[1])! - 1], weekday = Self.days[day.weekdayNumber]
        let two = { (n: Int) in String(format: "%02d", n) }
        return parts.map { part in
            guard case .token(let name) = part else { if case .text(let s) = part { return s } else { return "" } }
            return switch name {
            case "YYYY": date[0]
            case "YY": String(date[0].suffix(2))
            case "MMMM": month
            case "MMM": String(month.prefix(3))
            case "MM": date[1]
            case "M": String(Int(date[1])!)
            case "dddd": weekday
            case "ddd": String(weekday.prefix(3))
            case "DD": date[2]
            case "D": String(Int(date[2])!)
            case "HH": time.map { two($0 / 3600) } ?? name
            case "H": time.map { String($0 / 3600) } ?? name
            case "mm": time.map { two($0 / 60 % 60) } ?? name
            default: time.map { two($0 % 60) } ?? name
            }
        }.joined()
    }

    /// The day written this way, or nil if it is not one or not all of it is there.
    func day(_ written: String) -> Day? {
        guard let match = reader?.firstMatch(in: written, range: NSRange(written.startIndex..., in: written)) else { return nil }
        var year: Int?, month: Int?, day: Int?, n = 1
        for case .token(let name) in parts {
            guard let range = Range(match.range(at: n), in: written) else { return nil }
            let value = String(written[range])
            n += 1
            switch name {
            case "YYYY": year = Int(value)
            case "YY": year = Int(value).map { $0 + 2000 }
            case "MM", "M": month = Int(value)
            case "MMMM", "MMM": month = Self.months.firstIndex { $0.lowercased().hasPrefix(value.lowercased()) }.map { $0 + 1 }
            case "DD", "D": day = Int(value)
            default: break
            }
        }
        guard let year, let month, let day, let found = Day(String(format: "%04d-%02d-%02d", year, month, day)) else { return nil }
        // The weekday has to be right as well, and a day given twice the same both times.
        return text(found).caseInsensitiveCompare(written) == .orderedSame ? found : nil
    }
}
