import AppKit

/// Part of the planner: placed in a column, and as high as it needs to be.
protocol PlannerPart: NSView {
    /// Lays itself out for a width, and returns its height.
    func fit(_ width: CGFloat) -> CGFloat
}

/// Something in the planner that takes the keyboard.
protocol PlannerStop: NSView {
    /// Finds it again after the planner is drawn afresh.
    var key: String { get }
    /// The part of it the keyboard is on.
    var place: NSRect { get }
    /// Whether Tab stops here. The arrows reach everything.
    var isTabStop: Bool { get }
}

extension PlannerStop {
    var place: NSRect { bounds }
    var isTabStop: Bool { true }
}

enum PlannerLook {
    static func font(_ size: CGFloat = 12, _ weight: NSFont.Weight = .regular) -> NSFont { .monospacedDigitSystemFont(ofSize: size, weight: weight) }

    static func text(_ string: String, _ font: NSFont, _ color: NSColor, struck: Bool = false, wraps: Bool = false) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = wraps ? .byWordWrapping : .byTruncatingTail
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: style]
        if struck { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        return NSAttributedString(string: string, attributes: attributes)
    }

    static func draw(symbol: String, in box: NSRect, size: CGFloat, _ color: NSColor) {
        let look = NSImage.SymbolConfiguration(pointSize: size, weight: .regular).applying(.init(hierarchicalColor: color))
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(look) else { return }
        let place = NSRect(x: box.midX - image.size.width / 2, y: box.midY - image.size.height / 2, width: image.size.width, height: image.size.height)
        image.draw(in: place, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    /// Shows what has the keyboard.
    static func ring(_ view: NSView, radius: CGFloat = 4) {
        guard view.window?.firstResponder === view else { return }
        let ring = NSBezierPath(roundedRect: view.bounds.insetBy(dx: 1, dy: 1), xRadius: radius, yRadius: radius)
        ring.lineWidth = 2
        Theme.current.color(.accent).setStroke()
        ring.stroke()
    }
}

final class PlannerButton: NSButton, PlannerStop {
    enum Look { case plain, prominent, bare }
    let key: String
    private let look: Look
    private let symbol: String?
    private let run: () -> Void
    /// The space at each end.
    var pad: CGFloat = 10
    /// For one of a row of choices.
    var isOn = false { didSet { needsDisplay = true; setAccessibilityValue(isOn) } }

    init(_ key: String, _ title: String, symbol: String? = nil, _ look: Look = .plain, tip: String? = nil, run: @escaping () -> Void) {
        (self.key, self.symbol, self.look, self.run) = (key, symbol, look, run)
        super.init(frame: .zero)
        self.title = title
        isBordered = false
        focusRingType = .none
        toolTip = tip
        target = self
        action = #selector(pressed)
        setAccessibilityLabel(title.isEmpty ? tip : title)
    }

    required init?(coder: NSCoder) { nil }

    @objc private func pressed() { run() }

    override var acceptsFirstResponder: Bool { isEnabled }
    override func becomeFirstResponder() -> Bool { needsDisplay = true; return true }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }

    override func keyDown(with event: NSEvent) {
        if [" ", "\r", "\u{3}"].contains(event.charactersIgnoringModifiers) { if !event.isARepeat { performClick(nil) } } else { nextResponder?.keyDown(with: event) }
    }

    private var words: NSAttributedString { words(isOn || look == .prominent) }

    private func words(_ isBold: Bool) -> NSAttributedString {
        let theme = Theme.current
        return PlannerLook.text(title, PlannerLook.font(12, isBold ? .semibold : .regular), theme.color(look == .prominent ? .onFill : isOn ? .accent : look == .bare ? .secondary : .text))
    }

    /// The least width that shows it all, even in bold, so that choosing one of a row moves none of them.
    var width: CGFloat { title.isEmpty ? 26 : words(true).size().width.rounded(.up) + 2 * pad + (symbol == nil ? 0 : 18) }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current, shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        let base: ThemeColor = look == .prominent ? .fill : .background
        if look != .bare || isHighlighted {
            (isHighlighted ? theme.blend(.text, 0.12, into: base) : isOn ? theme.blend(.accent, 0.14, into: base) : theme.color(base)).setFill()
            shape.fill()
        }
        if look == .plain {
            theme.color(isOn ? .accent : .line).setStroke()
            shape.stroke()
        }
        let color = theme.color(look == .prominent ? .onFill : look == .bare ? .secondary : .text), words = words
        var x = title.isEmpty ? 0 : ((bounds.width - (width - 2 * pad)) / 2).rounded()
        if let symbol {
            PlannerLook.draw(symbol: symbol, in: NSRect(x: x, y: 0, width: title.isEmpty ? bounds.width : 12, height: bounds.height), size: 11, color)
            x += 18
        }
        if !title.isEmpty { words.draw(at: NSPoint(x: x, y: ((bounds.height - words.size().height) / 2).rounded())) }
        PlannerLook.ring(self)
    }
}

/// Typed in with a hardened editor, which the window provides.
final class PlannerField: NSTextField, PlannerStop, NSTextFieldDelegate {
    let key: String
    private let done: (PlannerField) -> Void
    /// Escape, or an arrow or Tab that leaves the field.
    var onLeave: (Selector) -> Bool = { _ in false }
    /// Each time something is typed.
    var onChange: () -> Void = {}
    /// Values to offer, if there are any.
    var suggestions: FieldSuggestions?

    init(_ key: String, _ hint: String, _ text: String = "", label: String, done: @escaping (PlannerField) -> Void) {
        (self.key, self.done) = (key, done)
        super.init(frame: .zero)
        let theme = Theme.current
        stringValue = text
        font = PlannerLook.font()
        isBordered = false
        drawsBackground = false
        focusRingType = .none
        textColor = theme.color(.text)
        placeholderAttributedString = PlannerLook.text(hint, PlannerLook.font(), theme.color(.secondary))
        usesSingleLineMode = true
        cell?.isScrollable = true
        cell?.wraps = false
        delegate = self
        setAccessibilityLabel(label)
    }

    required init?(coder: NSCoder) { nil }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
        if suggestions?.handle(command, in: textView) == true { return true }
        if command == #selector(NSResponder.insertNewline(_:)) { submit(); return true }
        return onLeave(command)
    }

    func controlTextDidChange(_ notification: Notification) {
        onChange()
        if let editor = currentEditor() as? NSTextView, !editor.hasMarkedText() { suggestions?.typed(stringValue, in: editor) }
    }

    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        // Once the field has its editor, and is where it will be.
        DispatchQueue.main.async { [weak self] in
            guard let self, let editor = self.currentEditor() as? NSTextView else { return }
            self.suggestions?.begin(editor)
        }
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) { suggestions?.end() }

    override func viewWillMove(toWindow window: NSWindow?) {
        if window == nil { suggestions?.end() }
        super.viewWillMove(toWindow: window)
    }

    func submit() { done(self) }
}

/// A field with a border round it.
final class PlannerFieldBox: NSView {
    let field: PlannerField
    init(_ field: PlannerField) {
        self.field = field
        super.init(frame: .zero)
        addSubview(field)
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        let height = field.intrinsicContentSize.height
        field.frame = NSRect(x: 5, y: ((bounds.height - height) / 2).rounded(), width: max(0, bounds.width - 10), height: height)
    }

    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(field) }

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current, box = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        theme.color(.background).setFill()
        box.fill()
        theme.color(.line).setStroke()
        box.stroke()
    }
}
