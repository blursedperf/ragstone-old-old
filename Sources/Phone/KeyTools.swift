import UIKit

/// The row of tools above the keyboard. While a link is being typed, it suggests notes in their place.
final class KeyTools: UIInputView {
    private unowned let view: NoteView
    private let scroll = UIScrollView(), row = UIStackView()
    private let hide = UIButton(type: .system)
    /// What a link can name.
    var names: () -> [String] = { [] }
    private var suggested: [String] = [], suggestedFor = 0

    init(_ view: NoteView) {
        self.view = view
        super.init(frame: CGRect(x: 0, y: 0, width: 320, height: 48), inputViewStyle: .default)
        allowsSelfSizing = true
        row.spacing = 2
        scroll.showsHorizontalScrollIndicator = false
        scroll.addSubview(row)
        hide.setImage(UIImage(systemName: "keyboard.chevron.compact.down"), for: .normal)
        hide.accessibilityLabel = "Hide the keyboard"
        hide.addAction(UIAction { [unowned view] _ in view.resignFirstResponder() }, for: .touchUpInside)
        for v in [scroll, hide] { v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v) }
        row.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 48),
            scroll.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor), scroll.topAnchor.constraint(equalTo: topAnchor), scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.trailingAnchor.constraint(equalTo: hide.leadingAnchor),
            hide.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor), hide.centerYAnchor.constraint(equalTo: centerYAnchor),
            hide.widthAnchor.constraint(equalToConstant: 48), hide.heightAnchor.constraint(equalToConstant: 48),
            row.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 6), row.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -6),
            row.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor), row.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            row.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])
        showTools()
        colour()
    }

    required init?(coder: NSCoder) { nil }

    func colour() {
        let theme = Theme.current
        backgroundColor = theme.color(.chrome)
        tintColor = theme.color(.text)
        hide.tintColor = theme.color(.secondary)
    }

    // MARK: Tools

    private func showTools() {
        fill([
            tool("link", "Link to a note") { $0.replace($0.selectedRange, with: "[[]]"); $0.selectedRange = NSRange(location: $0.selectedRange.location - 2, length: 0) },
            tool("bold", "Bold") { $0.wrap("**") },
            tool("italic", "Italic") { $0.wrap("*") },
            tool("checkmark.square", "Task") { $0.changeLine(LineTools.toggleTask) },
            tool("decrease.indent", "Less indent") { $0.changeLine(LineTools.outdent) },
            tool("increase.indent", "More indent") { $0.changeLine(LineTools.indent) },
            tool("number", "Heading") { $0.changeLine(LineTools.nextHeading) },
            tool("highlighter", "Highlight") { $0.wrap("==") },
            inserts(),
            tool("arrow.uturn.backward", "Undo") { $0.undoManager?.undo(); $0.onChange() },
            tool("arrow.uturn.forward", "Redo") { $0.undoManager?.redo(); $0.onChange() },
        ])
    }

    private func fill(_ views: [UIView]) {
        row.arrangedSubviews.forEach { $0.removeFromSuperview() }
        views.forEach(row.addArrangedSubview)
        scroll.contentOffset = .zero
    }

    private func tool(_ symbol: String, _ name: String, _ work: @escaping (NoteView) -> Void) -> UIButton {
        let button = UIButton(type: .system, primaryAction: UIAction { [unowned view] _ in work(view) })
        button.setImage(UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 17)), for: .normal)
        button.accessibilityLabel = name
        button.widthAnchor.constraint(equalToConstant: 46).isActive = true
        return button
    }

    /// What the / menu has on a Mac, without what needs a window of its own.
    private func inserts() -> UIButton {
        let button = tool("plus.square", "Insert") { _ in }
        button.showsMenuAsPrimaryAction = true
        button.menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] done in
            done(SlashMenu.items().compactMap { item in
                switch item.kind { case .line, .block, .inline: break; default: return nil }
                return UIAction(title: item.name, image: UIImage(systemName: item.symbol)) { _ in self?.insert(item.kind) }
            })
        }])
        return button
    }

    func insert(_ kind: SlashItem.Kind) {
        let (range, line) = view.caretLine, at = view.selectedRange.location - range.location
        let new = SlashMenu.applied(kind, to: line, from: at, to: at)
        view.replace(range, with: new.line)
        view.selectedRange = NSRange(location: range.location + new.caret, length: 0)
    }

    // MARK: Suggesting notes

    /// Call when the caret has moved or text has been typed.
    func update() {
        let (range, line) = view.caretLine, before = Array((line as NSString).substring(to: max(0, min(view.selectedRange.location - range.location, line.utf16.count))).utf16)
        guard view.selectedRange.length == 0, let start = NoteLink.openLink(in: before) else {
            if !suggested.isEmpty { suggested = []; showTools() }
            return
        }
        let found = NoteLink.matches(String(decoding: before[start...], as: UTF16.self), in: names(), limit: 12)
        guard found != suggested || range.location + start != suggestedFor else { return }
        if found.isEmpty { suggested = []; return showTools() }
        (suggested, suggestedFor) = (found, range.location + start)
        fill(found.map { name in
            var look = UIButton.Configuration.plain()
            look.title = name
            look.baseForegroundColor = Theme.current.color(.link)
            look.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10)
            return UIButton(configuration: look, primaryAction: UIAction { [weak self] _ in self?.choose(name, from: range.location + start) })
        })
    }

    func choose(_ name: String, from start: Int) {
        let caret = view.selectedRange.location, ns = view.text as NSString
        let isClosed = caret + 2 <= ns.length && ns.substring(with: NSRange(location: caret, length: 2)) == "]]"
        view.replace(NSRange(location: start, length: caret - start + (isClosed ? 2 : 0)), with: name + "]]")
        view.selectedRange = NSRange(location: start + name.utf16.count + 2, length: 0)
    }
}
