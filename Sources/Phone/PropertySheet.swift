import UIKit

/// Where a property's value is typed or chosen, or a new property is named. What other notes use is offered below.
final class PropertySheet: ThemedList, UITextFieldDelegate {
    enum Job { case name, value(String, PropertyKind) }

    private let properties: NoteProperties, job: Job
    private let field = UITextField(), picker = UIDatePicker()
    private var items: [String] = [], offered: [String] = []
    /// Given the name of a property to add, once this has gone.
    var onName: (String) -> Void = { _ in }

    private var kind: PropertyKind? { if case .value(_, let kind) = job { kind } else { nil } }
    private var name: String { if case .value(let name, _) = job { name } else { "" } }

    init(_ properties: NoteProperties, _ job: Job) {
        (self.properties, self.job) = (properties, job)
        super.init()
        guard case .value(let name, let kind) = job, let value = properties.block?.entry(name)?.property.value else { return }
        if case .list(let list) = value { items = list } else if kind == .list { if case .list(let list) = kind.converted(value) { items = list } } else { field.text = value.typed }
        if kind == .date, let day = Day(String(value.typed.prefix(10))) { picker.date = Self.date(day) }
    }

    required init?(coder: NSCoder) { nil }

    static func present(_ properties: NoteProperties, _ job: Job, over page: UIViewController, onName: @escaping (String) -> Void = { _ in }) {
        let list = PropertySheet(properties, job), sheet = UINavigationController(rootViewController: list)
        list.onName = onName
        sheet.sheetPresentationController?.detents = [.medium(), .large()]
        sheet.sheetPresentationController?.prefersGrabberVisible = true
        page.front.present(sheet, animated: UIView.areAnimationsEnabled)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = kind == nil ? "Add Property" : name
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .cancel, primaryAction: UIAction { [weak self] _ in self?.dismiss(animated: true) })
        navigationItem.rightBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { [weak self] _ in self?.done() })
        field.delegate = self
        field.returnKeyType = kind == .list ? .next : .done
        field.keyboardType = kind == .number ? .numbersAndPunctuation : .default
        field.clearButtonMode = .whileEditing
        field.placeholder = kind == nil ? "Name" : kind == .list ? "Add an item" : "Value"
        field.accessibilityLabel = field.placeholder
        field.autocapitalizationType = kind == nil ? .none : .sentences
        (field.smartQuotesType, field.smartDashesType, field.inlinePredictionType, field.writingToolsBehavior) = (.no, .no, .no, .none)
        field.addAction(UIAction { [weak self] _ in self?.typed() }, for: .editingChanged)
        (picker.datePickerMode, picker.preferredDatePickerStyle) = (.date, .inline)
        picker.calendar = Calendar(identifier: .gregorian)
        picker.tintColor = Theme.current.color(.accent)
        offered = offers()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if kind != .date { field.becomeFirstResponder() }
    }

    // MARK: Days

    private static func date(_ day: Day) -> Date {
        let parts = day.text.split(separator: "-").compactMap { Int($0) }
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12)) ?? Date()
    }

    // MARK: Saving

    /// False if what was typed can't be used, which is said.
    @discardableResult
    func done() -> Bool {
        let typed = (field.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let kind else {
            guard !typed.isEmpty else { dismiss(animated: true); return true }
            guard properties.block?.entry(typed) == nil else { tell("This note already has “\(typed)”"); return false }
            dismiss(animated: UIView.areAnimationsEnabled) { [onName] in onName(typed) }
            return true
        }
        switch kind {
        case .list:
            addItems()
            properties.set(name, to: .list(items))
        case .date: properties.set(name, to: .date(Day.today(picker.date).text))
        default:
            guard let value = kind.read(typed) else { tell("“\(typed)” is not a number"); return false }
            // A value left as it was keeps its quotes and so on.
            if value.typed != properties.block?.entry(name)?.property.value.typed { properties.set(name, to: value) }
        }
        dismiss(animated: UIView.areAnimationsEnabled)
        return true
    }

    private func addItems() {
        let new = (field.text ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        for item in new where !items.contains(item) { items.append(item) }
        field.text = ""
    }

    func textFieldShouldReturn(_ field: UITextField) -> Bool {
        if kind == .list, field.text?.isEmpty == false { addItems(); reload() } else { done() }
        return false
    }

    private func typed() {
        if kind == .list, field.text?.hasSuffix(",") == true { addItems(); return reload() }
        offered = offers()
        // The field's own row stays, so that it keeps the keyboard.
        tableView.reloadSections([1, 2], with: .none)
    }

    private func reload() {
        offered = offers()
        tableView.reloadSections([1, 2], with: .none)
    }

    // MARK: What other notes use

    private func offers() -> [String] {
        let typed = (field.text ?? "").trimmingCharacters(in: .whitespaces), all: [String]
        switch kind {
        case nil: all = properties.kinds.names.filter { properties.block?.entry($0) == nil }
        case .text, .list: all = properties.kinds.values(of: name).filter { !items.contains($0) }
        default: return []
        }
        // Until something is typed over it, the value there now does not narrow the list.
        let isAsWas = kind == .text && typed == properties.block?.entry(name)?.property.value.typed
        return Array((typed.isEmpty || isAsWas ? all : NoteLink.matches(typed, in: all, limit: 30)).filter { $0 != typed }.prefix(30))
    }

    // MARK: The list

    override func numberOfSections(in table: UITableView) -> Int { 3 }

    override func tableView(_ table: UITableView, numberOfRowsInSection section: Int) -> Int {
        switch section {
        case 0: 1
        case 1: kind == .list ? items.count : kind == .date ? 1 : 0
        default: offered.count
        }
    }

    override func tableView(_ table: UITableView, titleForHeaderInSection section: Int) -> String? { section == 2 && !offered.isEmpty ? "Used in other notes" : nil }

    override func tableView(_ table: UITableView, cellForRowAt place: IndexPath) -> UITableViewCell {
        let theme = Theme.current
        switch place.section {
        case 0:
            let cell = cell(""), inner: UIView = kind == .date ? picker : field
            cell.contentConfiguration = nil
            cell.selectionStyle = .none
            (field.font, field.textColor) = (Look.font(17), theme.color(.text))
            cell.contentView.add(inner)
            let edge: CGFloat = kind == .date ? 4 : 12
            NSLayoutConstraint.activate([inner.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor, constant: 16), inner.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor, constant: -12),
                                         inner.topAnchor.constraint(equalTo: cell.contentView.topAnchor, constant: edge), inner.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor, constant: -edge)])
            return cell
        case 1:
            guard kind == .list else { return cell("Clear the Date", symbol: "xmark") }
            let cell = cell(items[place.row]), remove = Look.button("xmark.circle.fill", "Remove \(items[place.row])") { [weak self, item = items[place.row]] in
                self?.items.removeAll { $0 == item }
                self?.reload()
            }
            remove.tintColor = theme.color(.secondary)
            remove.frame = CGRect(x: 0, y: 0, width: 44, height: 44)
            (cell.accessoryView, cell.selectionStyle) = (remove, .none)
            return cell
        default: return cell(offered[place.row], symbol: kind == nil ? properties.kinds.usual(offered[place.row])?.symbol : nil)
        }
    }

    override func tableView(_ table: UITableView, didSelectRowAt place: IndexPath) {
        table.deselectRow(at: place, animated: true)
        if place.section == 1, kind == .date {
            properties.set(name, to: .empty)
            dismiss(animated: UIView.areAnimationsEnabled)
        } else if place.section == 2 { choose(offered[place.row]) }
    }

    func choose(_ offer: String) {
        if kind == .list { items.append(offer); field.text = ""; reload() } else { field.text = offer; done() }
    }
}
