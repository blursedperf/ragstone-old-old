import UIKit

/// Back, forward, the note's name, open tabs and the menu.
final class HomeBar: UIView {
    var onBack: () -> Void = {}, onForward: () -> Void = {}, onTabs: () -> Void = {}
    var menu: () -> [UIMenuElement] = { [] }
    private lazy var back = Look.button("chevron.backward", "Back") { [weak self] in self?.onBack() }
    private lazy var forward = Look.button("chevron.forward", "Forward") { [weak self] in self?.onForward() }
    private lazy var tabs = Look.button("square.on.square", "Open tabs") { [weak self] in self?.onTabs() }
    private lazy var more = Look.button("ellipsis", "Menu") {}
    let title = CofferTitle()

    init() {
        super.init(frame: .zero)
        more.showsMenuAsPrimaryAction = true
        more.menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] done in done(self?.menu() ?? []) }])
        let row = UIStackView(arrangedSubviews: [back, forward, title, tabs, more])
        row.alignment = .center
        row.fill(self)
    }

    required init?(coder: NSCoder) { nil }

    func show(title text: String?, coffer: String, tabs count: Int, _ history: History) {
        title.show(text, in: coffer)
        back.isEnabled = history.canGoBack
        forward.isEnabled = history.canGoForward
        tabs.accessibilityValue = "\(count)"
    }

    func colour() {
        let theme = Theme.current
        title.colour()
        tintColor = theme.color(.secondary)
    }
}

/// The full width of the screen, down to its edge.
final class DrawbridgeButton: UIControl {
    private let icon = UIImageView(image: Look.symbol("magnifyingglass", 16)), label = UILabel()

    init() {
        super.init(frame: .zero)
        let row = UIStackView(arrangedSubviews: [icon, label])
        row.spacing = 8
        row.isUserInteractionEnabled = false
        label.text = "Drawbridge"
        add(row)
        NSLayoutConstraint.activate([row.centerXAnchor.constraint(equalTo: centerXAnchor), row.centerYAnchor.constraint(equalTo: topAnchor, constant: Look.barHeight / 2)])
        isAccessibilityElement = true
        accessibilityLabel = "Drawbridge"
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { nil }
    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.6 : 1 } }

    func colour() {
        let theme = Theme.current
        backgroundColor = theme.color(.topBar)
        icon.tintColor = theme.color(.accent)
        (label.font, label.textColor) = (Look.font(17), theme.color(.accent))
    }
}

/// Shown when no file is.
final class Placeholder: UIView {
    /// `onStart` is told whether to start in iCloud Drive.
    init(hasFolder: Bool, hasCloud: Bool, onStart: @escaping (Bool) -> Void, onChoose: @escaping () -> Void, onRun: @escaping (String) -> Void) {
        super.init(frame: .zero)
        let theme = Theme.current
        let title = Look.label(hasFolder ? "Nothing is open" : "Ragstone", Look.font(hasFolder ? 20 : 30, .semibold), theme.color(.heading))
        let about = Look.label(hasFolder ? "Find a note with the Drawbridge, or start here." : hasCloud ? "Your notes are kept in a folder called Ragstone in iCloud Drive, so your Mac has them too." : "iCloud Drive is off, so your notes are kept on this iPhone.",
                               Look.font(16), theme.color(.secondary), lines: 0)
        about.textAlignment = .center
        let column = UIStackView(arrangedSubviews: [title, about])
        (column.axis, column.alignment, column.spacing) = (.vertical, .center, 12)
        if !hasFolder {
            func button(_ title: String, isMain: Bool, _ work: @escaping () -> Void) -> UIButton {
                var look = isMain ? UIButton.Configuration.filled() : .plain()
                (look.title, look.baseForegroundColor) = (title, theme.color(isMain ? .onFill : .accent))
                if isMain { (look.baseBackgroundColor, look.buttonSize) = (theme.color(.fill), .large) }
                return UIButton(configuration: look, primaryAction: UIAction { _ in work() })
            }
            column.setCustomSpacing(28, after: about)
            if hasCloud { column.addArrangedSubview(button("Start in iCloud Drive", isMain: true) { onStart(true) }) }
            column.addArrangedSubview(button("Keep Notes on This iPhone", isMain: !hasCloud) { onStart(false) })
            column.addArrangedSubview(button("Open Another Folder…", isMain: false, onChoose))
        } else {
            column.setCustomSpacing(20, after: about)
            let choices = UIStackView()
            (choices.axis, choices.alignment, choices.spacing) = (.vertical, .leading, 4)
            column.addArrangedSubview(choices)
            for (id, icon, title) in [("app:new-note", "square.and.pencil", "New Note"), ("daily:today", "calendar", "Today’s Note"), ("tasks:open", "checklist", "Tasks")] {
                var look = UIButton.Configuration.plain()
                (look.title, look.image, look.imagePadding, look.baseForegroundColor) = (title, Look.symbol(icon, 17), 10, theme.color(.accent))
                choices.addArrangedSubview(UIButton(configuration: look, primaryAction: UIAction { _ in onRun(id) }))
            }
        }
        add(column)
        NSLayoutConstraint.activate([column.centerYAnchor.constraint(equalTo: centerYAnchor), column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32), column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -32)])
    }

    required init?(coder: NSCoder) { nil }
}
