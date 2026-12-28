import Foundation

/// A stretch of a day, in minutes from midnight.
struct TimeRange: Equatable {
    /// How long something is if only its start is given. Chosen in Settings.
    static var usual = 60
    var start: Int
    var end: Int

    init(_ start: Int, _ end: Int? = nil) {
        self.start = start
        let isAfter = end.map { $0 > start } == true
        self.end = isAfter ? end! : min(24 * 60, start + Self.usual)
    }

    /// 09:00–10:30
    var text: String { Self.clock(start) + "–" + Self.clock(end) }

    private static func clock(_ minutes: Int) -> String {
        let m = min(minutes, 24 * 60 - 1)
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    /// Reads 14:30, and also 2pm or 2:30 pm if `isTyped`.
    static func minutes(_ text: String, isTyped: Bool = false) -> Int? {
        guard let match = text.lowercased().wholeMatch(of: #/(\d{1,2})(?::(\d{2}))?\s?([ap]m)?/#), let hour = Int(match.1) else { return nil }
        let minute = match.2.flatMap { Int($0) }, half = match.3
        guard (minute ?? 0) < 60 else { return nil }
        guard let half else { return minute != nil && hour < 24 ? hour * 60 + minute! : nil }
        guard isTyped, (1...12).contains(hour) else { return nil }
        return (hour % 12 + (half == "pm" ? 12 : 0)) * 60 + (minute ?? 0)
    }

    private static let clockPattern = #"(\d{1,2}(?::\d{2})?(?:\s?[AaPp][Mm])?)"#
    private static let lead = try! NSRegularExpression(pattern: #"^\s*\#(clockPattern)(?:\s*(?:[-–—]|to)\s*\#(clockPattern))?\s+(\S.*)$"#)

    /// The time at the start of "09:00–10:30 Torts" and what follows it.
    static func leading(_ text: String, isTyped: Bool = false) -> (range: TimeRange, rest: String)? {
        let all = text as NSString
        guard let match = lead.firstMatch(in: text, range: NSRange(location: 0, length: all.length)),
              let start = minutes(all.substring(with: match.range(at: 1)), isTyped: isTyped) else { return nil }
        var end: Int?
        if match.range(at: 2).location != NSNotFound {
            end = minutes(all.substring(with: match.range(at: 2)), isTyped: isTyped)
            guard end != nil else { return nil }
        }
        return (TimeRange(start, end), all.substring(with: match.range(at: 3)))
    }
}
