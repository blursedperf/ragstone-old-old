import UIKit

/// The Drawbridge's tabs. They scroll sideways if there is no room for them all.
final class SlabBar: UIScrollView {
    var onChoose: (Slab) -> Void = { _ in }
    private let row = UIStackView()
    private var buttons: [Slab: UIButton] = [:]
    private var last: Slab??

    init() {
        super.init(frame: .zero)
        showsHorizontalScrollIndicator = false
        add(row)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 44), row.heightAnchor.constraint(equalTo: frameLayoutGuide.heightAnchor),
            row.leadingAnchor.constraint(equalTo: contentLayoutGuide.leadingAnchor, constant: 6), row.trailingAnchor.constraint(equalTo: contentLayoutGuide.trailingAnchor, constant: -6),
            row.topAnchor.constraint(equalTo: contentLayoutGuide.topAnchor), row.bottomAnchor.constraint(equalTo: contentLayoutGuide.bottomAnchor),
        ])
        for slab in Slab.allCases {
            let button = UIButton(configuration: .plain(), primaryAction: UIAction { [weak self] _ in self?.onChoose(slab) })
            buttons[slab] = button
            row.addArrangedSubview(button)
        }
    }

    required init?(coder: NSCoder) { nil }

    /// Nil while there are results.
    func show(_ chosen: Slab?) {
        let theme = Theme.drawbridge
        for (slab, button) in buttons {
            let isOn = slab == chosen
            var look = UIButton.Configuration.plain()
            look.image = Look.symbol(slab.icon, 13)
            look.imagePadding = 5
            look.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 9, bottom: 6, trailing: 9)
            look.attributedTitle = AttributedString(slab.title, attributes: AttributeContainer([.font: Look.font(14, .medium)]))
            look.baseForegroundColor = theme.color(isOn ? .text : .secondary)
            look.background.backgroundColor = isOn ? theme.color(.selection) : .clear
            look.background.cornerRadius = 8
            look.background.backgroundInsets = NSDirectionalEdgeInsets(top: 4, leading: 2, bottom: 6, trailing: 2)
            button.configuration = look
            button.isSelected = isOn
        }
        guard last != .some(chosen) else { return }
        last = .some(chosen)
        guard let button = chosen.flatMap({ buttons[$0] }) else { return }
        DispatchQueue.main.async { [weak self] in self.map { $0.layoutIfNeeded(); $0.scrollRectToVisible(button.frame.insetBy(dx: -24, dy: 0), animated: false) } }
    }
}
