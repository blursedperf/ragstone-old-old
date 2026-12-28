import UIKit

/// Back, forward, the note's name, open tabs and the menu.
final class HomeBar: UIView {
    var onBack: () -> Void = {}, onForward: () -> Void = {}, onTabs: () -> Void = {}
    var menu: () -> [UIMenuElement] = { [] }
    private lazy var back = Look.button("chevron.backward", "Back") { [weak self] in self?.onBack() }
    private lazy var forward = Look.button("chevron.forward", "Forward") { [weak self] in self?.onForward() }
    private lazy var tabs = Look.button("square.on.square", "Open tabs") { [weak self] in self?.onTabs() }
    private lazy var more = Look.button("ellipsis", "Menu") {}
    private let title = UILabel()

    init() {
        super.init(frame: .zero)
        title.lineBreakMode = .byTruncatingTail
        title.setContentHuggingPriority(.defaultLow, for: .horizontal)
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        more.showsMenuAsPrimaryAction = true
        more.menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] done in done(self?.menu() ?? []) }])
        let row = UIStackView(arrangedSubviews: [back, forward, title, tabs, more])
        row.alignment = .center
        row.fill(self)
    }

    required init?(coder: NSCoder) { nil }

    func show(title text: String, tabs count: Int, _ history: History) {
        title.text = text
        title.accessibilityTraits = .header
        back.isEnabled = history.canGoBack
        forward.isEnabled = history.canGoForward
        tabs.accessibilityValue = "\(count)"
    }

    func colour() {
        let theme = Theme.current
        (title.font, title.textColor) = (Look.font(15, .medium), theme.color(.text))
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
    init(hasFolder: Bool, onChoose: @escaping () -> Void, onOwn: @escaping () -> Void) {
        super.init(frame: .zero)
        let theme = Theme.current
        let title = Look.label(hasFolder ? "Nothing is open" : "Ragstone", Look.font(hasFolder ? 20 : 30, .semibold), theme.color(.heading))
        let about = Look.label(hasFolder ? "Tap the Drawbridge to find a note, or to make one." : "Choose the folder that holds your notes. It can be one in iCloud Drive that your Mac uses too.",
                               Look.font(16), theme.color(.secondary), lines: 0)
        about.textAlignment = .center
        let column = UIStackView(arrangedSubviews: [title, about])
        (column.axis, column.alignment, column.spacing) = (.vertical, .center, 12)
        if !hasFolder {
            var look = UIButton.Configuration.filled()
            (look.title, look.baseBackgroundColor, look.baseForegroundColor, look.buttonSize) = ("Choose Folder…", theme.color(.fill), theme.color(.onFill), .large)
            var plain = UIButton.Configuration.plain()
            (plain.title, plain.baseForegroundColor) = ("Keep Notes on This iPhone", theme.color(.accent))
            column.setCustomSpacing(28, after: about)
            column.addArrangedSubview(UIButton(configuration: look, primaryAction: UIAction { _ in onChoose() }))
            column.addArrangedSubview(UIButton(configuration: plain, primaryAction: UIAction { _ in onOwn() }))
        }
        add(column)
        NSLayoutConstraint.activate([column.centerYAnchor.constraint(equalTo: centerYAnchor), column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 32), column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -32)])
    }

    required init?(coder: NSCoder) { nil }
}
