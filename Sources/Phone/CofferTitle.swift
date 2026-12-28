import UIKit

/// In the middle of the top bar: the open file, and below it the Coffer, which a tap switches.
final class CofferTitle: UIButton {
    private let title = UILabel(), coffer = UILabel()
    private let house = UIImageView(image: Look.symbol("house", 11)), arrow = UIImageView(image: Look.symbol("chevron.down", 10))
    var coffers: (@escaping ([UIMenuElement]) -> Void) -> Void = { $0([]) }

    init() {
        super.init(frame: .zero)
        let below = UIStackView(arrangedSubviews: [house, coffer, arrow])
        (below.spacing, below.alignment) = (4, .center)
        let column = UIStackView(arrangedSubviews: [title, below])
        (column.axis, column.alignment, column.spacing, column.isUserInteractionEnabled) = (.vertical, .leading, 1, false)
        add(column)
        NSLayoutConstraint.activate([
            column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4), column.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -4),
            column.centerYAnchor.constraint(equalTo: centerYAnchor), heightAnchor.constraint(equalToConstant: 44),
        ])
        for icon in [house, arrow] { icon.setContentHuggingPriority(.required, for: .horizontal); icon.setContentCompressionResistancePriority(.required, for: .horizontal) }
        setContentHuggingPriority(.defaultLow, for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        showsMenuAsPrimaryAction = true
        menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] done in self?.coffers(done) ?? done([]) }])
        accessibilityHint = "Switches Coffer"
    }

    required init?(coder: NSCoder) { nil }
    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.6 : 1 } }

    func show(_ file: String?, in name: String) {
        title.text = file
        title.isHidden = file == nil
        coffer.text = name
        accessibilityLabel = [file, "Coffer: " + name].compactMap { $0 }.joined(separator: ", ")
        colour()
    }

    /// The Coffer's name is larger when no file is open.
    func colour() {
        let theme = Theme.current
        (title.font, title.textColor) = (Look.font(15, .medium), theme.color(.text))
        (coffer.font, coffer.textColor) = (title.isHidden ? Look.font(16, .medium) : Look.font(12), theme.color(.accent))
        (house.tintColor, arrow.tintColor) = (theme.color(.accent), theme.color(.accent))
    }
}
