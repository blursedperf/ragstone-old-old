import UIKit

/// Light or dark mode, and the theme for each.
final class SettingsList: ThemedList {
    private enum Part: Int, CaseIterable { case mode, light, dark, about }
    private var store: ThemeStore { .shared }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Settings"
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) })
    }

    override func numberOfSections(in table: UITableView) -> Int { Part.allCases.count }

    override func tableView(_ table: UITableView, titleForHeaderInSection section: Int) -> String? { ["Appearance", "Light Theme", "Dark Theme", "About"][section] }

    override func tableView(_ table: UITableView, titleForFooterInSection section: Int) -> String? {
        Part(rawValue: section) == .about ? "Ragstone has no code for using the internet, and keeps no record of what you do. Only iCloud Drive, if your notes are in it, sends them anywhere. Keyboards from other apps are turned off here, as they can send what you type to their makers." : nil
    }

    override func tableView(_ table: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch Part(rawValue: section)! {
        case .mode: ThemeStore.Mode.allCases.count
        case .light, .dark: themes(section).count
        case .about: 1
        }
    }

    private func themes(_ section: Int) -> [Theme] { store.themes(dark: section == Part.dark.rawValue) }

    override func tableView(_ table: UITableView, cellForRowAt place: IndexPath) -> UITableViewCell {
        let title: String, isOn: Bool
        switch Part(rawValue: place.section)! {
        case .mode:
            let mode = ThemeStore.Mode.allCases[place.row]
            (title, isOn) = (mode.title, mode == store.mode)
        case .light, .dark:
            title = themes(place.section)[place.row].name
            isOn = title == (place.section == Part.dark.rawValue ? store.dark : store.light).name
        case .about: (title, isOn) = ("Version " + (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""), false)
        }
        let cell = cell(title, isChosen: isOn)
        cell.accessoryType = isOn ? .checkmark : .none
        if Part(rawValue: place.section) == .about { cell.selectionStyle = .none }
        return cell
    }

    override func tableView(_ table: UITableView, didSelectRowAt place: IndexPath) {
        switch Part(rawValue: place.section)! {
        case .mode: store.mode = ThemeStore.Mode.allCases[place.row]
        case .light, .dark: store.choose(themes(place.section)[place.row].name, dark: place.section == Part.dark.rawValue)
        case .about: break
        }
    }
}
