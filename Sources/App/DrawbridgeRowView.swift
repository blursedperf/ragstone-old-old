import AppKit

/// What a row of the Drawbridge shows: a symbol, a name, some detail and a shortcut.
final class DrawbridgeRowView: NSTableCellView {
    static func height(_ result: DrawbridgeResult) -> CGFloat { result.excerpt?.text.isEmpty == false ? 44 : 30 }

    private static let iconEdge: CGFloat = 14
    /// Clicks to the left of this are on the icon.
    static let textEdge = iconEdge + 24

    init(_ result: DrawbridgeResult) {
        super.init(frame: .zero)
        let theme = Theme.drawbridge
        let icon = NSImageView(image: NSImage(systemSymbolName: result.icon, accessibilityDescription: nil) ?? NSImage())
        icon.contentTintColor = theme.color(result.iconColor)
        icon.symbolConfiguration = .init(pointSize: 13, weight: .regular)
        let title = NSTextField(labelWithString: result.title)
        title.font = .systemFont(ofSize: 13)
        title.textColor = theme.color(result.isStruck ? .secondary : .text)
        if result.isStruck {
            title.attributedStringValue = NSAttributedString(string: result.title, attributes: [
                .font: title.font!, .foregroundColor: title.textColor!, .strikethroughStyle: NSUnderlineStyle.single.rawValue,
            ])
        }
        title.lineBreakMode = .byTruncatingTail
        title.setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
        let detail = NSTextField(labelWithString: result.detail)
        detail.font = .systemFont(ofSize: 11)
        detail.textColor = theme.color(.secondary)
        detail.lineBreakMode = .byTruncatingTail
        detail.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let keys = NSTextField(labelWithString: result.keys)
        keys.font = .systemFont(ofSize: 12)
        keys.textColor = theme.color(.secondary)

        let top = NSStackView(views: [title, detail])
        top.alignment = .firstBaseline
        top.spacing = 8
        let text = NSStackView(views: [top])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 1
        if let excerpt = result.excerpt, !excerpt.text.isEmpty { text.addArrangedSubview(Self.label(excerpt, theme)) }
        for v in [icon, text, keys] {
            v.translatesAutoresizingMaskIntoConstraints = false
            addSubview(v)
        }
        text.setHuggingPriority(.defaultLow, for: .horizontal)
        text.setClippingResistancePriority(.defaultLow, for: .horizontal)
        keys.setContentCompressionResistancePriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.iconEdge + CGFloat(result.indent) * 18),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 20),
            text.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            text.trailingAnchor.constraint(lessThanOrEqualTo: keys.leadingAnchor, constant: -12),
            text.centerYAnchor.constraint(equalTo: centerYAnchor),
            keys.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
            keys.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        if let isOpen = result.isOpen { setAccessibilityExpanded(isOpen) }
        setAccessibilityLabel([result.title, result.detail, result.excerpt?.text ?? "", result.keys].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    required init?(coder: NSCoder) { nil }

    private static func label(_ excerpt: Excerpt, _ theme: Theme) -> NSTextField {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let text = NSMutableAttributedString(string: excerpt.text, attributes: [
            .font: NSFont.systemFont(ofSize: 11), .foregroundColor: theme.color(.secondary), .paragraphStyle: style,
        ])
        for hit in excerpt.hits { text.addAttributes([.font: NSFont.boldSystemFont(ofSize: 11), .foregroundColor: theme.color(.text)], range: hit) }
        let label = NSTextField(labelWithAttributedString: text)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }
}

/// The name above a group of results.
final class DrawbridgeHeaderView: NSTableCellView {
    static let height: CGFloat = 28

    init(_ title: String) {
        super.init(frame: .zero)
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 11, weight: .semibold)
        label.textColor = Theme.drawbridge.color(.secondary)
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4),
        ])
    }

    required init?(coder: NSCoder) { nil }
}

/// Marks the chosen row in the theme's colours.
final class DrawbridgeRowBackground: NSTableRowView {
    override var isEmphasized: Bool { get { false } set {} }
    override func drawSelection(in dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 8, dy: 1), xRadius: 6, yRadius: 6)
        Theme.drawbridge.color(.selection).setFill()
        shape.fill()
    }
}
