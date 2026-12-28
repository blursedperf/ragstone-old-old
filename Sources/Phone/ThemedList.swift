import UIKit

/// A list in the theme's colours, for open tabs and settings.
class ThemedList: UITableViewController {
    init() { super.init(style: .insetGrouped) }
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        table()
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
    }

    @objc func themeChanged() { table(); tableView.reloadData() }

    private func table() {
        let theme = Theme.current, look = UINavigationBarAppearance()
        look.configureWithOpaqueBackground()
        look.backgroundColor = theme.color(.chrome)
        look.shadowColor = .clear
        look.titleTextAttributes = [.foregroundColor: theme.color(.text)]
        (navigationItem.standardAppearance, navigationItem.scrollEdgeAppearance) = (look, look)
        navigationController?.navigationBar.tintColor = theme.color(.accent)
        tableView.backgroundColor = theme.color(.chrome)
        tableView.separatorColor = theme.color(.line)
    }

    func cell(_ title: String, detail: String? = nil, symbol: String? = nil, isChosen: Bool = false) -> UITableViewCell {
        let cell = UITableViewCell(style: .default, reuseIdentifier: nil), theme = Theme.current
        var content = cell.defaultContentConfiguration()
        (content.text, content.secondaryText, content.image) = (title, detail, symbol.flatMap { Look.symbol($0) })
        content.textProperties.font = Look.font(16)
        content.textProperties.color = theme.color(.text)
        content.textProperties.numberOfLines = 2
        content.secondaryTextProperties.font = Look.font(13)
        content.secondaryTextProperties.color = theme.color(.secondary)
        content.imageProperties.tintColor = theme.color(isChosen ? .accent : .secondary)
        cell.contentConfiguration = content
        cell.backgroundColor = theme.color(.background)
        cell.tintColor = theme.color(.accent)
        let back = UIView()
        back.backgroundColor = theme.color(.selection)
        cell.selectedBackgroundView = back
        return cell
    }

    override func tableView(_ table: UITableView, willDisplayHeaderView view: UIView, forSection section: Int) { colour(view) }
    override func tableView(_ table: UITableView, willDisplayFooterView view: UIView, forSection section: Int) { colour(view) }
    private func colour(_ view: UIView) { (view as? UITableViewHeaderFooterView)?.textLabel?.textColor = Theme.current.color(.secondary) }
}

/// The open tabs, as a list. Swiping one closes it.
final class TabsSheet: UINavigationController {
    init(_ home: Home) {
        super.init(nibName: nil, bundle: nil)
        viewControllers = [TabsList(home)]
        sheetPresentationController?.detents = [.medium(), .large()]
        sheetPresentationController?.prefersGrabberVisible = true
    }

    required init?(coder: NSCoder) { nil }
}

final class TabsList: ThemedList {
    private let home: Home
    init(_ home: Home) { self.home = home; super.init() }
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Open Tabs"
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .add, primaryAction: UIAction { [weak self] _ in
            guard let self else { return }
            self.dismiss(animated: true) { self.home.openDrawbridge() }
        })
        navigationItem.rightBarButtonItem?.accessibilityLabel = "New tab"
    }

    override func tableView(_ table: UITableView, numberOfRowsInSection section: Int) -> Int { home.tabs.count }

    override func tableView(_ table: UITableView, cellForRowAt place: IndexPath) -> UITableViewCell {
        let url = home.tabs[place.row], label = TabLabel.labels(for: home.tabs.map(TabItem.file), root: home.finder?.root)[place.row]
        let cell = cell(label.title, detail: home.path(url).map(FolderMap.folder).flatMap { $0.isEmpty ? nil : $0 }, symbol: label.symbol, isChosen: url == home.shown)
        cell.accessoryType = url == home.shown ? .checkmark : .none
        return cell
    }

    override func tableView(_ table: UITableView, didSelectRowAt place: IndexPath) {
        let url = home.tabs[place.row]
        dismiss(animated: true)
        home.show(url)
    }

    override func tableView(_ table: UITableView, trailingSwipeActionsConfigurationForRowAt place: IndexPath) -> UISwipeActionsConfiguration? {
        let close = UIContextualAction(style: .normal, title: "Close") { [weak self] _, _, done in
            guard let self else { return done(false) }
            self.home.close(self.home.tabs[place.row])
            self.tableView.reloadData()
            done(true)
            if self.home.tabs.isEmpty { self.dismiss(animated: true) }
        }
        close.backgroundColor = Theme.current.color(.secondary)
        return UISwipeActionsConfiguration(actions: [close])
    }
}
