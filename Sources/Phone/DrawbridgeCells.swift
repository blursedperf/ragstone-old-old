import UIKit

/// One result: a symbol, a name, some detail under it, and a button for what else can be done.
final class DrawbridgeCell: UITableViewCell {
    var onIcon: (() -> Void)? { didSet { icon.isUserInteractionEnabled = onIcon != nil } }
    var onMore: (() -> Void)? { didSet { more.isHidden = onMore == nil; more.alpha = 1 } }
    private lazy var icon = Look.button("circle", "Check off") { [weak self] in self?.onIcon?() }
    private lazy var more = Look.button("ellipsis", "More") { [weak self] in self?.onMore?() }
    private let title = UILabel(), detail = UILabel(), count = UILabel()
    private var indent: NSLayoutConstraint!

    override init(style: CellStyle, reuseIdentifier: String?) {
        super.init(style: .default, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectedBackgroundView = UIView()
        let text = UIStackView(arrangedSubviews: [title, detail])
        (text.axis, text.spacing) = (.vertical, 1)
        let row = UIStackView(arrangedSubviews: [icon, text, count, more])
        (row.alignment, row.spacing) = (.center, 2)
        row.setCustomSpacing(8, after: text)
        title.numberOfLines = 2
        detail.numberOfLines = 2
        count.setContentCompressionResistancePriority(.required, for: .horizontal)
        count.setContentHuggingPriority(.required, for: .horizontal)
        contentView.add(row)
        indent = row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 6)
        NSLayoutConstraint.activate([indent, row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -8),
                                     row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 2), row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -2)])
    }

    required init?(coder: NSCoder) { nil }

    func show(_ result: DrawbridgeResult) {
        let theme = Theme.drawbridge
        (onIcon, onMore) = (nil, nil)
        indent.constant = 6 + CGFloat(result.indent) * 18
        selectedBackgroundView?.backgroundColor = theme.color(.selection)
        icon.setImage(Look.symbol(result.icon, result.isOpen == nil ? 17 : 13), for: .normal)
        icon.tintColor = theme.color(result.iconColor)
        // Without its own action, the symbol is part of the row.
        icon.accessibilityElementsHidden = result.task == nil
        more.tintColor = theme.color(.secondary)
        title.attributedText = NSAttributedString(string: result.title, attributes: [
            .font: Look.font(16), .foregroundColor: theme.color(result.isStruck ? .secondary : .text), .strikethroughStyle: result.isStruck ? NSUnderlineStyle.single.rawValue : 0,
        ])
        // A folder's number goes at the end of its row, and anything longer goes below.
        let isCount = result.isOpen != nil
        // A folder with nothing more to do keeps the space, so that the numbers line up.
        if isCount { (more.isHidden, more.alpha) = (false, 0) }
        (count.text, count.font, count.textColor) = (isCount ? result.detail : nil, Look.font(14), theme.color(.secondary))
        if let excerpt = result.excerpt, !excerpt.text.isEmpty {
            let text = NSMutableAttributedString(string: excerpt.text, attributes: [.font: Look.font(13), .foregroundColor: theme.color(.secondary)])
            for hit in excerpt.hits { text.addAttributes([.font: Look.font(13, .bold), .foregroundColor: theme.color(.text)], range: hit) }
            detail.attributedText = text
        } else {
            detail.attributedText = NSAttributedString(string: isCount ? "" : result.detail, attributes: [.font: Look.font(13), .foregroundColor: theme.color(.secondary)])
        }
        detail.isHidden = detail.attributedText?.length == 0
    }
}

/// The name above a group of results.
final class DrawbridgeHeader: UITableViewCell {
    private let label = UILabel()

    override init(style: CellStyle, reuseIdentifier: String?) {
        super.init(style: .default, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        contentView.add(label)
        label.accessibilityTraits = .header
        NSLayoutConstraint.activate([label.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 18), label.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -18),
                                     label.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16), label.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4)])
    }

    required init?(coder: NSCoder) { nil }

    func show(_ title: String) { (label.text, label.font, label.textColor) = (title, Look.font(13, .semibold), Theme.drawbridge.color(.secondary)) }
}

/// A week to choose a day from, with the weeks on either side a tap away.
final class WeekCell: UITableViewCell {
    private let row = UIStackView()

    override init(style: CellStyle, reuseIdentifier: String?) {
        super.init(style: .default, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        contentView.add(row)
        NSLayoutConstraint.activate([row.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 4), row.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -4),
                                     row.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 8), row.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4)])
    }

    required init?(coder: NSCoder) { nil }

    func show(_ strip: DayStrip, _ choose: @escaping (Day) -> Void) {
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        func arrow(_ symbol: String, _ name: String, _ days: Int) -> UIView {
            let button = UIButton(type: .system, primaryAction: UIAction { _ in choose(strip.chosen + days) })
            button.setImage(Look.symbol(symbol, 14), for: .normal)
            button.tintColor = Theme.drawbridge.color(.secondary)
            button.accessibilityLabel = name
            button.widthAnchor.constraint(equalToConstant: 32).isActive = true
            return button
        }
        let days = UIStackView(arrangedSubviews: strip.items.map { DayButton($0, isChosen: $0.day == strip.chosen, isToday: $0.day == strip.today, choose) })
        days.distribution = .fillEqually
        [arrow("chevron.backward", "The week before", -7), days, arrow("chevron.forward", "The week after", 7)].forEach(row.addArrangedSubview)
    }
}

private final class DayButton: UIControl {
    init(_ item: DayStrip.Item, isChosen: Bool, isToday: Bool, _ choose: @escaping (Day) -> Void) {
        super.init(frame: .zero)
        let theme = Theme.drawbridge
        let name = Look.label(item.day.shortWeekday, .systemFont(ofSize: 11, weight: isToday ? .semibold : .regular), theme.color(isToday ? .accent : .secondary))
        let number = Look.label("\(item.day.dayOfMonth)", .systemFont(ofSize: 17, weight: isToday || isChosen ? .semibold : .regular), theme.color(isChosen ? .onFill : isToday ? .accent : .text))
        let back = UIView()
        back.backgroundColor = isChosen ? theme.color(.fill) : .clear
        back.layer.cornerRadius = 18
        // A dot for a note, and a ring for tasks still to do.
        let marks = UIStackView(arrangedSubviews: [(item.hasNote, false), (item.hasTasks, true)].filter(\.0).map { _, isRing in
            let dot = UIImageView(image: UIImage(systemName: isRing ? "circle" : "circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 5, weight: .bold)))
            dot.tintColor = theme.color(.secondary)
            return dot
        })
        marks.spacing = 3
        add(back, name, number, marks)
        for view in [back, name, number, marks] { view.isUserInteractionEnabled = false; view.centerXAnchor.constraint(equalTo: centerXAnchor).isActive = true }
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 72), name.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            back.topAnchor.constraint(equalTo: topAnchor, constant: 20), back.widthAnchor.constraint(equalToConstant: 36), back.heightAnchor.constraint(equalToConstant: 36),
            number.centerYAnchor.constraint(equalTo: back.centerYAnchor), marks.topAnchor.constraint(equalTo: back.bottomAnchor, constant: 4),
        ])
        isAccessibilityElement = true
        accessibilityTraits = isChosen ? [.button, .selected] : .button
        accessibilityLabel = item.day.fullName + (item.hasNote ? ", has a note" : "") + (item.hasTasks ? ", has tasks to do" : "")
        addAction(UIAction { _ in choose(item.day) }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { nil }
}
