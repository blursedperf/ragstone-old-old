import UIKit

/// The Drawbridge: a sheet that rises from the bottom, to find a note, run a command or make something.
final class DrawbridgeSheet: UIViewController {
    enum Row { case header(String), back(String), result(DrawbridgeResult) }

    let home: Home
    let field = UITextField(), table = UITableView(frame: .zero, style: .plain)
    private let slabs = SlabBar(), empty = UILabel(), glass = UIImageView(image: Look.symbol("magnifyingglass"))
    private lazy var close = Look.button("xmark", "Close") { [weak self] in self?.dismiss(animated: true) }
    private let edge = Look.line()
    private(set) var rows: [Row] = []

    var slab = Slab(rawValue: UserDefaults.standard.string(forKey: "slab") ?? "") ?? .coffer
    /// The lists opened from a result, each with how far down the one before was.
    private(set) var trail: [(list: DrawbridgeList, offset: CGPoint)] = []
    /// The group of search results being shown whole.
    private var only: String?
    var openFolders: Set<String> = []
    var wholeGroups: Set<String> = []
    var day = Day.today()
    var taskView = TaskView.saved(in: .standard) { didSet { taskView.save(in: .standard) } }

    init(_ home: Home) {
        self.home = home
        super.init(nibName: nil, bundle: nil)
        guard let sheet = sheetPresentationController else { return }
        sheet.detents = [.custom(identifier: .init("most")) { $0.maximumDetentValue * 0.78 }, .large()]
        sheet.prefersGrabberVisible = true
        sheet.preferredCornerRadius = 14
        // A list scrolls before the sheet grows.
        sheet.prefersScrollingExpandsWhenScrolledToEdge = false
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        field.returnKeyType = .go
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.spellCheckingType = .no
        field.inlinePredictionType = .no
        field.writingToolsBehavior = .none
        field.clearButtonMode = .whileEditing
        field.delegate = self
        field.accessibilityLabel = "Search"
        field.addAction(UIAction { [weak self] _ in self?.typed() }, for: .editingChanged)
        glass.contentMode = .center
        table.dataSource = self
        table.delegate = self
        table.separatorStyle = .none
        table.keyboardDismissMode = .onDrag
        table.sectionHeaderTopPadding = 0
        table.backgroundColor = .clear
        table.register(DrawbridgeCell.self, forCellReuseIdentifier: "result")
        table.register(DrawbridgeHeader.self, forCellReuseIdentifier: "header")
        table.register(WeekCell.self, forCellReuseIdentifier: "week")
        empty.numberOfLines = 0
        empty.textAlignment = .center
        slabs.onChoose = { [weak self] in self?.show($0) }
        view.add(glass, field, close, slabs, edge, table, empty)
        NSLayoutConstraint.activate([
            glass.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12), glass.widthAnchor.constraint(equalToConstant: 32), glass.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            field.leadingAnchor.constraint(equalTo: glass.trailingAnchor, constant: 4), field.trailingAnchor.constraint(equalTo: close.leadingAnchor, constant: -4),
            field.topAnchor.constraint(equalTo: view.topAnchor, constant: 20), field.heightAnchor.constraint(equalToConstant: 48),
            close.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -6), close.centerYAnchor.constraint(equalTo: field.centerYAnchor),
            slabs.topAnchor.constraint(equalTo: field.bottomAnchor), slabs.leadingAnchor.constraint(equalTo: view.leadingAnchor), slabs.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            edge.topAnchor.constraint(equalTo: slabs.bottomAnchor), edge.leadingAnchor.constraint(equalTo: view.leadingAnchor), edge.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.topAnchor.constraint(equalTo: edge.bottomAnchor), table.leadingAnchor.constraint(equalTo: view.leadingAnchor), table.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            table.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
            empty.topAnchor.constraint(equalTo: edge.bottomAnchor, constant: 40), empty.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32), empty.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32),
        ])
        themeChanged()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Asked to type something, such as a new task.
        if field.text?.isEmpty == false { field.becomeFirstResponder() }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        home.excerpts.forget()
    }

    func themeChanged() {
        guard isViewLoaded else { return }
        let theme = Theme.drawbridge
        view.backgroundColor = theme.color(.chrome)
        edge.backgroundColor = theme.color(.line)
        view.tintColor = theme.color(.accent)
        (glass.tintColor, close.tintColor) = (theme.color(.secondary), theme.color(.secondary))
        (field.font, field.textColor) = (Look.font(17), theme.color(.text))
        field.attributedPlaceholder = NSAttributedString(string: "Search, or type > # / + !", attributes: [.foregroundColor: theme.color(.faint)])
        (empty.font, empty.textColor) = (Look.font(16), theme.color(.secondary))
        refresh()
    }

    // MARK: What is shown

    /// Whether a slab is showing, and not results.
    var isOnSlab: Bool { trail.isEmpty && (field.text ?? "").isEmpty }

    func type(_ text: String) {
        field.text = text
        typed()
    }

    private func typed() {
        (trail, only) = ([], nil)
        refresh()
        table.contentOffset = .zero
    }

    func show(_ slab: Slab) {
        self.slab = slab
        UserDefaults.standard.set(slab.rawValue, forKey: "slab")
        type("")
    }

    func open(_ list: DrawbridgeList) {
        trail.append((list, table.contentOffset))
        refresh()
        table.contentOffset = .zero
    }

    /// Back to the start of the trail, or one step.
    func back(toStart: Bool = false) {
        guard let place = (toStart ? trail.first : trail.last)?.offset else { return }
        trail = toStart ? [] : trail.dropLast()
        refresh()
        table.layoutIfNeeded()
        table.contentOffset = place
    }

    func showAll(_ group: String) {
        if isOnSlab { wholeGroups.insert(group) } else { only = group }
        refresh()
    }

    func refresh() {
        guard isViewLoaded, var search = home.search() else { return }
        (search.taskView, search.day, search.isDaily) = (taskView, day, slab == .daily)
        let text = field.text ?? ""
        let groups = trail.last.map { search.groups($0.list) } ?? (isOnSlab ? search.groups(on: slab, open: slab == .tasks ? wholeGroups : openFolders) : search.groups(for: text, only: only))
        rows = groups.flatMap { group -> [Row] in
            var rows = (group.title.isEmpty ? [] : [Row.header(group.heading)]) + group.results.map(Row.result)
            if let total = group.total, total > group.results.count, only == nil {
                rows.append(.result(DrawbridgeResult(title: "Show all \(total)", icon: "chevron.down", action: .showAll(group.title))))
            }
            return rows
        }
        if !trail.isEmpty { rows.insert(.back("Back"), at: 0) }
        slabs.show(isOnSlab ? slab : nil)
        empty.text = !rows.isEmpty ? nil : isOnSlab ? hint(slab.empty, phone: slab == .properties ? "No note has properties yet." : slab.empty) : "Nothing found"
        table.reloadData()
    }

    /// The titles in the list, for the tests.
    var titles: [String] { rows.map { switch $0 { case .header(let title): "[\(title)]"; case .back(let title): title; case .result(let result): result.title } } }
}
