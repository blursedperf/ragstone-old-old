import AppKit

/// How the planner is set up.
enum PlannerSettings {
    static let changed = Notification.Name("PlannerSettingsChanged")
    enum AtLaunch: String, CaseIterable {
        case nothing, note, planner, both
        var title: String { switch self { case .nothing: "Only what was open"; case .note: "Today’s note"; case .planner: "The planner"; case .both: "Today’s note and the planner" } }
    }

    private static var defaults: UserDefaults { Session.defaults }

    private static func set(_ value: Any?, _ key: String) {
        defaults.set(value, forKey: key)
        apply()
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// Makes new blocks as long as was chosen.
    static func apply() { TimeRange.usual = blockLength }

    /// At least one hour, whatever was saved.
    static var hours: PlanHours {
        get {
            let saved = PlanHours()
            let first = min(max(defaults.object(forKey: "plannerFirstHour") as? Int ?? saved.first, 0), 23)
            return PlanHours(first: first, last: min(max(defaults.object(forKey: "plannerLastHour") as? Int ?? saved.last, first + 1), 24))
        }
        set {
            defaults.set(newValue.first, forKey: "plannerFirstHour")
            set(newValue.last, "plannerLastHour")
        }
    }

    /// In minutes.
    static let lengths = Array(stride(from: 15, through: 180, by: 15))
    static var blockLength: Int {
        get { (defaults.object(forKey: "plannerBlockLength") as? Int).flatMap { lengths.contains($0) ? $0 : nil } ?? 60 }
        set { set(newValue, "plannerBlockLength") }
    }

    static var atLaunch: AtLaunch {
        get { defaults.string(forKey: "plannerAtLaunch").flatMap(AtLaunch.init) ?? .nothing }
        set { set(newValue.rawValue, "plannerAtLaunch") }
    }

    /// 1 for Sunday or 2 for Monday. Nil follows the Mac.
    static var weekStart: Int? {
        get { (defaults.object(forKey: "plannerWeekStart") as? Int).flatMap { [1, 2].contains($0) ? $0 : nil } }
        set { set(newValue, "plannerWeekStart") }
    }

    static var firstWeekday: Int { weekStart ?? Calendar.current.firstWeekday }
}

final class PlannerSettingsPage: SettingsPage {
    override func addRows() {
        let launch = PlannerSettings.AtLaunch.allCases
        add("At launch, open", popUp(launch.map(\.title), launch.firstIndex(of: PlannerSettings.atLaunch)) { PlannerSettings.atLaunch = launch[$0] }, about: "Beside the tabs that were open. Today’s note is made if there is none.")
        let hours = PlannerSettings.hours, name = { (hour: Int) in String(format: "%02d:00", hour) }
        add("First hour shown", popUp((0...23).map(name), hours.first) { [weak self] in
            PlannerSettings.hours = PlanHours(first: $0, last: max($0 + 1, PlannerSettings.hours.last))
            self?.fill()
        })
        add("Last hour shown", popUp((1...24).map(name), hours.last - 1) { [weak self] in
            PlannerSettings.hours = PlanHours(first: min($0, PlannerSettings.hours.first), last: $0 + 1)
            self?.fill()
        }, about: "Blocks at other times are listed above the hours.")
        let lengths = PlannerSettings.lengths
        add("New blocks last", popUp(lengths.map { TimeRange(0, $0).length }, lengths.firstIndex(of: PlannerSettings.blockLength)) { PlannerSettings.blockLength = lengths[$0] }, about: "Also any written with only a start time.")
        let starts = [nil, 2, 1]
        add("Weeks start on", popUp(["As on this Mac", "Monday", "Sunday"], starts.firstIndex(of: PlannerSettings.weekStart)) { PlannerSettings.weekStart = starts[$0] })
    }
}
