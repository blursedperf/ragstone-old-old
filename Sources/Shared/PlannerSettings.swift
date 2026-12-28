import Foundation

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
