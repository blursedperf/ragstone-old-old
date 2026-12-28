import AppKit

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
