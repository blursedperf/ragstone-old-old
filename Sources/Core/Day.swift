import Foundation

/// A day of the calendar, with no time or time zone.
struct Day: Hashable, Comparable {
    private static let calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// Days since 1 January 2001.
    private let number: Int
    private init(number: Int) { self.number = number }

    private init?(_ parts: DateComponents) {
        guard let date = Self.calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day)) else { return nil }
        number = Int((date.timeIntervalSinceReferenceDate / 86_400).rounded(.down))
    }

    /// Reads 2026-12-28. Nil if there is no such day.
    init?(_ text: String) {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        self.init(DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        guard self.text == text else { return nil }
    }

    /// Today where the user is.
    static func today(_ now: Date = Date()) -> Day {
        Day(Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: now)) ?? Day(number: 0)
    }

    static func < (a: Day, b: Day) -> Bool { a.number < b.number }
    static func + (day: Day, days: Int) -> Day { Day(number: day.number + days) }
    static func - (a: Day, b: Day) -> Int { a.number - b.number }

    /// As it is written in notes.
    var text: String {
        let parts = Self.calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    private var date: Date { Date(timeIntervalSinceReferenceDate: Double(number) * 86_400) }
    private func shown(_ style: Date.FormatStyle) -> String {
        var style = style
        style.timeZone = .gmt
        return date.formatted(style)
    }

    /// The seven days of its week. `first` is 1 for Sunday to 7 for Saturday, as the system counts.
    func week(startingOn first: Int) -> [Day] {
        // Day 0 was a Monday, which is 2.
        let back = (((number + 1) % 7 + 7) % 7 - (first - 1) + 7) % 7
        return (0..<7).map { self + ($0 - back) }
    }

    /// The six weeks that show its month, with days of the months on either side.
    func month(startingOn first: Int) -> [Day] {
        let start = firstOfMonth.week(startingOn: first)[0]
        return (0..<42).map { start + $0 }
    }

    var firstOfMonth: Day { self + (1 - dayOfMonth) }
    /// The first day of a month before or after this one.
    func firstOfMonth(after months: Int) -> Day {
        // The middle of a month is never near its ends, however long the months between are.
        var day = firstOfMonth
        for _ in 0..<abs(months) { day = (day + (months > 0 ? 45 : -15)).firstOfMonth }
        return day
    }
    func isInMonth(of day: Day) -> Bool { firstOfMonth == day.firstOfMonth }
    /// "December 2026"
    var monthName: String { shown(.dateTime.month(.wide).year()) }

    var dayOfMonth: Int { Self.calendar.component(.day, from: date) }
    var shortWeekday: String { shown(.dateTime.weekday(.abbreviated)) }

    /// "Monday, 28 December 2026": always the same, because it is written in notes.
    var fullName: String {
        let style = Date.FormatStyle(locale: Locale(identifier: "en_AU"))
        return "\(shown(style.weekday(.wide))), \(dayOfMonth) \(shown(style.month(.wide))) \(text.prefix(4))"
    }

    var weekday: String { shown(.dateTime.weekday(.wide)) }
    /// "28 Dec 2026", in the order used where the user is.
    var name: String { shown(.dateTime.day().month(.abbreviated).year()) }

    /// "28 Dec"
    var shortName: String { shown(.dateTime.day().month(.abbreviated)) }
    /// 0 for Sunday to 6 for Saturday.
    var weekdayNumber: Int { ((number + 1) % 7 + 7) % 7 }
    var isWeekend: Bool { [0, 6].contains(weekdayNumber) }

    /// How a due date reads next to today.
    func name(from today: Day) -> String {
        switch self - today {
        case 0: "Today"
        case 1: "Tomorrow"
        case -1: "Yesterday"
        case ..<0: "\(today - self) days overdue"
        case ..<7: weekday
        default: name
        }
    }

    /// How a day reads when nothing is due on it.
    func plainName(from today: Day) -> String { (-1...6).contains(self - today) ? name(from: today) : name }
}
