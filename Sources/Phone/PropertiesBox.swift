import UIKit

/// The box itself: a row for each property, with its kind, name and value. A tap on a value changes it.
final class PropertiesBox: UIView {
    private static let rowHeight: CGFloat = 44
    /// By the property's place in the block.
    var onValue: (Int) -> Void = { _ in }, onAdd: () -> Void = {}, onText: () -> Void = {}
    var menu: (Int) -> [UIMenuElement] = { _ in [] }
    /// The box takes more room, or less.
    var onResize: () -> Void = {}
    /// A phone has little room, so a note opens with them folded away.
    private(set) var isFolded = true
    private(set) var rows: [Row] = []
    private var shown: (block: PropertyBlock, kinds: [PropertyKind], isFolded: Bool, theme: String, size: CGFloat)?

    private lazy var fold = BoxButton { [weak self] in self?.toggleFold() }
    private lazy var asText = BoxButton { [weak self] in self?.onText() }
    private lazy var add = BoxButton { [weak self] in self?.onAdd() }

    /// The views of one property.
    struct Row { let kind: BoxButton, name: UILabel, value: BoxButton, parts: [UILabel], line: UIView }

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        layer.cornerRadius = 8
        layer.borderWidth = 1
        asText.accessibilityLabel = "Edit as text"
        for view in [fold, asText, add] { addSubview(view) }
    }

    required init?(coder: NSCoder) { nil }

    /// Touches between the buttons place no caret in the lines underneath.
    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool { gesture is UIPanGestureRecognizer }

    func unfold() { if isFolded { toggleFold() } }

    private func toggleFold() {
        isFolded.toggle()
        onResize()
    }

    // MARK: What it shows

    func show(_ block: PropertyBlock, _ used: PropertyKinds) {
        let kinds = block.entries.map { used.kind(of: $0.property) }, theme = Theme.current, size = Look.font(16).pointSize
        if let shown, shown.block == block, shown.kinds == kinds, shown.isFolded == isFolded, shown.theme == theme.name, shown.size == size { return }
        shown = (block, kinds, isFolded, theme.name, size)
        backgroundColor = theme.color(.background)
        layer.borderColor = theme.color(.line).cgColor
        fold.look(isFolded ? "chevron.right" : "chevron.down", isFolded ? "Properties  \(kinds.count)" : "Properties", .secondary, 14)
        fold.accessibilityValue = isFolded ? "Closed" : "Open"
        asText.look("chevron.left.forwardslash.chevron.right", nil, .secondary, 14)
        add.look("plus", "Add property", .secondary, 14)
        add.isHidden = isFolded
        for row in rows { ([row.kind, row.name, row.value, row.line] + row.parts).forEach { $0.removeFromSuperview() } }
        rows = isFolded ? [] : zip(block.entries, kinds).enumerated().map { make($0, $1.0.property, $1.1, theme) }
    }

    private func make(_ n: Int, _ property: Property, _ kind: PropertyKind, _ theme: Theme) -> Row {
        let button = BoxButton {}, value = BoxButton { [weak self] in self?.onValue(n) }, line = UIView()
        button.look(kind.symbol, nil, .secondary, 15)
        button.accessibilityLabel = "\(property.name), \(kind.name)"
        button.showsMenuAsPrimaryAction = true
        button.menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] done in done(self?.menu(n) ?? []) }])
        let name = Look.label(property.name, Look.font(15), theme.color(.secondary), lines: 2)
        name.isAccessibilityElement = false
        var parts: [UILabel] = []
        if case .checkbox(let on) = property.value {
            value.look(on ? "checkmark.square.fill" : "square", nil, on ? .accent : .secondary, 19)
            value.contentHorizontalAlignment = .leading
            value.accessibilityValue = on ? "On" : "Off"
        } else if case .list(let items) = property.value, !items.isEmpty {
            parts = items.map { item in
                let chip = ChipLabel()
                (chip.text, chip.font, chip.textColor) = (Self.words(.text(item)), Look.font(15), theme.color(.text))
                (chip.layer.cornerRadius, chip.clipsToBounds, chip.backgroundColor) = (6, true, theme.color(.codeBackground))
                return chip
            }
            value.accessibilityValue = items.joined(separator: ", ")
        } else {
            let words = Self.words(property.value), isLink = Self.link(property.value) != nil
            parts = [Look.label(words.isEmpty ? "Empty" : words, Look.font(16), theme.color(words.isEmpty ? .faint : isLink ? .link : .text), lines: 0)]
            value.accessibilityValue = words
        }
        value.accessibilityLabel = property.name
        line.backgroundColor = theme.color(.hairline)
        for view in [line, button, name] + parts + [value] { addSubview(view) }
        return Row(kind: button, name: name, value: value, parts: parts, line: line)
    }

    static func words(_ value: Property.Value) -> String {
        switch value {
        case .text(let s): ShownValue.of(.text(s), "").text
        case .date(let s): Day(s)?.name ?? s
        default: value.typed
        }
    }

    /// The note that a value is nothing but a link to.
    static func link(_ value: Property.Value) -> String? { if case .text(let s) = value { ShownValue.of(.text(s), "").link } else { nil } }

    // MARK: Where things go

    /// Places everything for the width it has, and returns the height it needs.
    func arrange() -> CGFloat {
        let width = bounds.width, start = min(170, max(110, width * 0.36)), pad: CGFloat = 8
        fold.frame = CGRect(x: 0, y: 0, width: width - Self.rowHeight, height: Self.rowHeight)
        asText.frame = CGRect(x: width - Self.rowHeight, y: 0, width: Self.rowHeight, height: Self.rowHeight)
        var y = Self.rowHeight
        for row in rows {
            let room = width - start - pad
            var x = start, top = y + 10, tall: CGFloat = 0
            for part in row.parts {
                let isChip = part is ChipLabel, fit = part.sizeThatFits(CGSize(width: room, height: .greatestFiniteMagnitude))
                let size = CGSize(width: min(fit.width, room).rounded(.up), height: fit.height.rounded(.up))
                if isChip, x > start, x + size.width > start + room { (x, top, tall) = (start, top + tall + 6, 0) }
                part.frame = CGRect(origin: CGPoint(x: x, y: top), size: size)
                (x, tall) = (x + size.width + 6, max(tall, size.height))
            }
            let words = row.name.sizeThatFits(CGSize(width: start - 44 - pad, height: .greatestFiniteMagnitude))
            let height = max(Self.rowHeight, top - y + tall + 10, words.height + 20).rounded(.up)
            // One line sits in the middle of its row.
            if let only = row.parts.first, height == Self.rowHeight { row.parts.forEach { $0.center.y = y + height / 2 }; _ = only }
            row.name.frame = CGRect(x: 42, y: y, width: start - 42 - pad, height: min(height, max(Self.rowHeight, words.height + 20)))
            row.kind.frame = CGRect(x: 0, y: y, width: 42, height: Self.rowHeight)
            row.value.frame = CGRect(x: start - 4, y: y, width: width - start + 4, height: height)
            row.line.frame = CGRect(x: 0, y: y, width: width, height: 1)
            y += height
        }
        add.frame = CGRect(x: 0, y: y, width: width, height: Self.rowHeight)
        return isFolded ? Self.rowHeight : y + Self.rowHeight
    }
}

/// A button on the page. The page's own taps, which place the caret, do not start on it.
final class BoxButton: UIButton {
    init(_ work: @escaping () -> Void) {
        super.init(frame: .zero)
        addAction(UIAction { _ in work() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { nil }

    func look(_ symbol: String, _ words: String?, _ color: ThemeColor, _ size: CGFloat) {
        var look = UIButton.Configuration.plain()
        look.image = Look.symbol(symbol, size)
        look.baseForegroundColor = Theme.current.color(color)
        look.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: words == nil ? 4 : 13, bottom: 0, trailing: 4)
        if let words {
            look.attributedTitle = AttributedString(words, attributes: AttributeContainer([.font: Look.font(15)]))
            look.imagePadding = 10
            contentHorizontalAlignment = .leading
        }
        configuration = look
    }

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool { gesture.view === self || gesture is UIPanGestureRecognizer }
}

/// One item of a list, with room round it.
final class ChipLabel: UILabel {
    private let room = UIEdgeInsets(top: 3, left: 8, bottom: 3, right: 8)
    override func drawText(in box: CGRect) { super.drawText(in: box.inset(by: room)) }
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let fit = super.sizeThatFits(CGSize(width: size.width - 16, height: size.height))
        return CGSize(width: fit.width + 16, height: fit.height + 6)
    }
}
