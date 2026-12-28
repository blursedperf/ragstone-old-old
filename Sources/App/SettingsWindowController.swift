import AppKit

/// The Settings window. Changes are made at once, and saved in the app's own container.
final class SettingsWindowController: NSWindowController {
    private weak var main: MainWindowController?

    init() {
        let pages = NSTabViewController()
        pages.tabStyle = .toolbar
        let window = NSWindow(contentViewController: pages)
        window.styleMask = [.titled, .closable]
        window.isRestorable = false
        super.init(window: window)
        for (title, symbol, page) in [("Appearance", "paintpalette", AppearancePage()), ("Drawbridge", "sidebar.left", DrawbridgePage { [weak self] in self?.main?.drawbridge }),
                                      ("Planner", "calendar", PlannerSettingsPage()), ("Daily Notes", "sun.max", DailyNotesPage { [weak self] in self?.main }), ("Files", "folder", FilesPage()), ("Security", "lock", SecurityPage())] as [(String, String, SettingsPage)] {
            page.title = title
            let item = NSTabViewItem(viewController: page)
            item.label = title
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            pages.addTabViewItem(item)
        }
        window.center()
    }

    required init?(coder: NSCoder) { nil }

    func show(_ main: MainWindowController) {
        self.main = main
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// A page of settings: a name on the left, and a control with a line about it on the right.
class SettingsPage: NSViewController {
    private let grid = NSGridView()

    override func loadView() {
        grid.rowSpacing = 14
        grid.columnSpacing = 14
        grid.translatesAutoresizingMaskIntoConstraints = false
        view = NSView()
        view.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: view.topAnchor, constant: 22), grid.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -22),
            grid.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28), grid.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
            view.widthAnchor.constraint(equalToConstant: 600),
        ])
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        fill()
        preferredContentSize = view.fittingSize
    }

    func fill() {
        while grid.numberOfRows > 0 {
            let row = grid.row(at: 0)
            for n in 0..<row.numberOfCells { row.cell(at: n).contentView?.removeFromSuperview() }
            grid.removeRow(at: 0)
        }
        addRows()
        if grid.numberOfColumns > 1 {
            grid.column(at: 0).xPlacement = .trailing
            grid.column(at: 0).width = 170
        }
    }

    /// For each page to add its own.
    func addRows() {}

    func add(_ name: String, _ control: NSView, _ about: String = "", _ extra: NSView? = nil) {
        let label = NSTextField(labelWithString: name.isEmpty ? "" : name + ":")
        let note = NSTextField(wrappingLabelWithString: about)
        note.font = .systemFont(ofSize: 11)
        note.textColor = .secondaryLabelColor
        note.isSelectable = false
        note.preferredMaxLayoutWidth = 340
        let right = NSStackView(views: [control] + (extra.map { [$0] } ?? []) + (about.isEmpty ? [] : [note]))
        right.orientation = .vertical
        right.alignment = .leading
        right.spacing = 5
        grid.addRow(with: [label, right]).rowAlignment = .firstBaseline
    }

    /// What was typed is used on Return, or when the keyboard goes elsewhere. False puts back what was there.
    func field(_ text: String, _ placeholder: String, _ change: @escaping (String) -> Bool) -> NSTextField { SettingField(text, placeholder, change) }

    override func viewWillDisappear() {
        super.viewWillDisappear()
        view.window?.makeFirstResponder(nil)
    }

    func popUp(_ choices: [String], _ chosen: Int?, _ change: @escaping (Int) -> Void) -> NSPopUpButton {
        let button = PopUp(change)
        // Not addItems(withTitles:), which drops repeats.
        for title in choices { button.menu?.addItem(NSMenuItem(title: title, action: nil, keyEquivalent: "")) }
        button.selectItem(at: chosen ?? 0)
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 200).isActive = true
        return button
    }

    func checkBox(_ title: String, _ isOn: Bool, _ change: @escaping (Bool) -> Void) -> NSButton { CheckBox(title, isOn, change) }

    func button(_ title: String, _ action: Selector, _ target: AnyObject? = nil) -> NSButton { NSButton(title: title, target: target, action: action) }
}

private final class SettingField: NSTextField, NSTextFieldDelegate {
    private var change: (String) -> Bool = { _ in true }
    private var saved = ""
    convenience init(_ text: String, _ placeholder: String, _ change: @escaping (String) -> Bool) {
        self.init(string: text)
        (saved, self.change, placeholderString, delegate) = (text, change, placeholder, self)
        widthAnchor.constraint(equalToConstant: 240).isActive = true
    }
    func controlTextDidEndEditing(_ notification: Notification) {
        guard stringValue != saved else { return }
        if change(stringValue) { saved = stringValue } else {
            NSSound.beep()
            stringValue = saved
        }
    }
}

private final class PopUp: NSPopUpButton {
    private var change: (Int) -> Void = { _ in }
    convenience init(_ change: @escaping (Int) -> Void) {
        self.init(frame: .zero, pullsDown: false)
        self.change = change
        target = self
        action = #selector(chosen)
    }
    @objc private func chosen() { change(indexOfSelectedItem) }
}

private final class CheckBox: NSButton {
    private var change: (Bool) -> Void = { _ in }
    convenience init(_ title: String, _ isOn: Bool, _ change: @escaping (Bool) -> Void) {
        self.init(checkboxWithTitle: title, target: nil, action: nil)
        self.change = change
        state = isOn ? .on : .off
        target = self
        action = #selector(chosen)
    }
    @objc private func chosen() { change(state == .on) }
}
