import AppKit

/// The box of a note's properties. Arrows move about in it, and Return changes what they are on.
final class PropertiesView: NSView, NSMenuItemValidation {
    /// What the keyboard is on. A row being added comes after the others.
    enum Focus: Equatable { case header, type(Int), name(Int), value(Int), add, kind }
    /// A property being added: its name, then the kind of value it holds, if no other note has it.
    struct Draft { var name = "", choosing: PropertyKind? }

    weak var properties: PropertiesCoordinator?
    let editor = PropertyEditor.make()
    private(set) lazy var suggestions = SuggestionList(editor, label: "Used in other notes")

    private(set) var block = PropertyBlock([])
    private(set) var kinds: [PropertyKind] = []
    /// As it was when the properties were last read.
    private(set) var used = PropertyKinds(nil)
    var draft: Draft? { didSet { needsFit = true } }
    var focus = Focus.add { didSet { if focus != oldValue { announce() }; needsDisplay = true } }
    private(set) var editing: Focus?
    /// Return in the value of a property just added goes on to add another.
    var justAdded: String?
    var isCollapsed = false { didSet { needsFit = true } }
    private(set) var layout = PropertiesLayout([], width: 200, isCollapsed: true, Theme.current)
    private var needsFit = true

    var boxHeight: CGFloat { layout.height }
    var hasKeyboard: Bool { window?.firstResponder === self || window?.firstResponder === editor }
    var entries: [PropertyBlock.Entry] { block.entries }

    init() {
        super.init(frame: .zero)
        clipsToBounds = true
        editor.delegate = self
        editor.onLeave = { [weak self] in self?.left() }
        suggestions.onChoose = { [weak self] in self?.accept($0) }
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Properties")
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    // MARK: What it shows

    func reset() {
        stop()
        (draft, justAdded, isCollapsed, focus) = (nil, nil, false, .add)
        (block, kinds) = (PropertyBlock([]), [])
    }

    func show(_ new: PropertyBlock, isUndoing: Bool) {
        guard new != block else { return }
        let old = block
        block = new
        // The property being typed in has gone, or is another one.
        if let editing, let n = row(editing), n >= old.entries.count ? draft == nil : name(of: editing) != old.entries[n].property.name { stop() }
        // Back on what was undone.
        if isUndoing, hasKeyboard, let n = entries.indices.first(where: { !old.entries.indices.contains($0) || old.entries[$0].property != entries[$0].property }) { focus = .name(n) }
        if let n = row(focus), n >= entries.count + (draft == nil ? 0 : 1) { focus = entries.isEmpty ? .add : .value(entries.count - 1) }
        reload()
    }

    /// Reads the kinds again, which can change while the properties do not.
    func reload() {
        used = properties?.kinds ?? used
        kinds = entries.map { used.kind(of: $0.property) }
        needsFit = true
        needsDisplay = true
    }

    func row(_ focus: Focus) -> Int? {
        switch focus {
        case .type(let n), .name(let n), .value(let n): n
        case .kind: entries.count
        default: nil
        }
    }

    private func name(of focus: Focus) -> String? { row(focus).flatMap { entries.indices.contains($0) ? entries[$0].property.name : $0 == entries.count ? draft?.name : nil } }

    func fit(_ width: CGFloat) {
        guard needsFit || layout.width != width else { return }
        needsFit = false
        var contents = zip(entries, kinds).map { PropertiesLayout.Content(name: $0.property.name, value: $0.property.value, kind: $1) }
        if let draft { contents.append(.init(name: draft.name, value: .empty, kind: .text, isChoosing: draft.choosing != nil)) }
        if let editing, let n = row(editing), contents.indices.contains(n) { contents[n].typing = (editing == .name(n), editor.string) }
        layout = PropertiesLayout(contents, width: width, isCollapsed: isCollapsed, Theme.current)
        placeEditor()
    }

    /// Something in the box is a different size.
    func changed() {
        needsFit = true
        properties?.resize()
    }

    private func placeEditor() {
        guard let editing, let n = row(editing), layout.rows.indices.contains(n) else { return editor.frame = .zero }
        editor.frame = editing == .name(n) ? layout.rows[n].name : layout.rows[n].field
    }

    // MARK: Typing

    func edit(_ place: Focus) {
        guard let n = row(place) else { return }
        let isName = place == .name(n)
        if !isName {
            guard entries.indices.contains(n) else { return }
            guard entries[n].isSimple else { return NSSound.beep() }
            if kinds[n] == .checkbox { return toggle(n) }
        }
        if editing != nil { finish(saving: true) }
        guard name(of: place) != nil else { return }
        (focus, editing) = (place, place)
        if editor.superview !== self { addSubview(editor) }
        let value = isName ? name(of: place)! : kinds[n] == .list ? "" : entries[n].property.value.typed
        editor.fill(value, Theme.current)
        editor.setAccessibilityLabel(isName ? "Property name" : name(of: place))
        changed()
        window?.makeFirstResponder(editor)
        suggest(all: true)
    }

    /// Stops typing without saving.
    func stop() {
        guard editing != nil else { return }
        editing = nil
        suggestions.close()
        editor.frame = .zero
        if window?.firstResponder === editor { window?.makeFirstResponder(self) }
        needsFit = true
        needsDisplay = true
    }

    /// The keyboard went somewhere else.
    private func left() {
        guard editing != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.editing != nil, self.window?.firstResponder !== self.editor else { return }
            let holder = self.window?.firstResponder
            self.finish(saving: true)
            if self.draft?.choosing != nil { self.choose() }
            if let holder, holder !== self.window?.firstResponder { self.window?.makeFirstResponder(holder) }
        }
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let theme = Theme.current, edge = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 6, yRadius: 6)
        theme.color(.background).setFill()
        edge.fill()
        NSGraphicsContext.saveGraphicsState()
        edge.addClip()
        symbol(isCollapsed ? "chevron.right" : "chevron.down", in: NSRect(x: 4, y: 3, width: 24, height: 24), .secondary, size: 10)
        let title = isCollapsed && !entries.isEmpty ? "Properties  \(entries.count)" : "Properties"
        put(title, .secondary, x: 34, in: layout.headerFrame)
        symbol("chevron.left.forwardslash.chevron.right", in: layout.yaml, .secondary, size: 11)
        ring(.header, layout.headerFrame)
        for (n, row) in layout.rows.enumerated() { draw(row, n, theme) }
        if !isCollapsed {
            line(layout.add.minY)
            symbol("plus", in: NSRect(x: 4, y: layout.add.minY + 3, width: 24, height: 24), .secondary, size: 11)
            put("Add property", .secondary, x: 34, in: layout.add)
            ring(.add, layout.add)
        }
        NSGraphicsContext.restoreGraphicsState()
        theme.color(.line).setStroke()
        edge.stroke()
    }

    private func draw(_ row: PropertiesLayout.Row, _ n: Int, _ theme: Theme) {
        line(row.frame.minY)
        theme.color(.hairline).setFill()
        NSRect(x: layout.divider, y: row.frame.minY, width: 1, height: row.frame.height).fill(using: .sourceOver)
        let isDraft = n == entries.count, kind = isDraft ? draft?.choosing ?? .text : kinds[n]
        symbol(kind.symbol, in: row.icon, .secondary, size: 12)
        if editing != .name(n) { CellStack(row.nameText, width: row.name.width).draw(at: row.name.origin) }
        for (frame, choice) in row.kinds {
            let isChosen = choice == draft?.choosing
            if isChosen {
                theme.color(.fill).setFill()
                NSBezierPath(roundedRect: frame, xRadius: 5, yRadius: 5).fill()
            }
            symbol(choice.symbol, in: NSRect(x: frame.minX + 4, y: frame.minY, width: 20, height: frame.height), isChosen ? .onFill : .secondary, size: 11)
            put(choice.name, isChosen ? .onFill : .text, x: frame.minX + 27, in: frame)
        }
        for chip in row.chips {
            theme.color(.codeBackground).setFill()
            NSBezierPath(roundedRect: chip.frame, xRadius: 5, yRadius: 5).fill()
            NSGraphicsContext.saveGraphicsState()
            NSRect(x: chip.frame.minX, y: chip.frame.minY, width: chip.frame.width - 20, height: chip.frame.height).clip()
            chip.text.draw(at: NSPoint(x: chip.frame.minX + 7, y: chip.frame.minY + 1))
            NSGraphicsContext.restoreGraphicsState()
            symbol("xmark", in: chip.cross, .secondary, size: 8)
        }
        if !isDraft, kind == .checkbox, case .checkbox(let on) = entries[n].property.value {
            symbol(on ? "checkmark.square.fill" : "square", in: NSRect(x: row.field.minX - 3, y: row.field.minY - 2, width: 22, height: 22), on ? .accent : .secondary, size: 14)
        } else if editing != .value(n), !isDraft { CellStack(row.valueText, width: row.field.width).draw(at: row.field.origin) }
        ring(.type(n), row.icon)
        ring(.name(n), NSRect(x: 28, y: row.frame.minY, width: layout.divider - 28, height: row.frame.height))
        ring(.value(n), row.value)
    }

    private func line(_ y: CGFloat) {
        Theme.current.color(.hairline).setFill()
        NSRect(x: 0, y: y, width: bounds.width, height: 1).fill(using: .sourceOver)
    }

    private func put(_ s: String, _ color: ThemeColor, x: CGFloat, in frame: NSRect) {
        let text = PropertiesLayout.text(s, Theme.current.color(color), Theme.current)
        text.draw(at: NSPoint(x: x, y: (frame.midY - text.size().height / 2).rounded()))
    }

    private func symbol(_ name: String, in frame: NSRect, _ color: ThemeColor, size: CGFloat) {
        let look = NSImage.SymbolConfiguration(pointSize: size, weight: .regular).applying(.init(paletteColors: [Theme.current.color(color)]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(look) else { return }
        image.draw(in: NSRect(x: frame.midX - image.size.width / 2, y: frame.midY - image.size.height / 2, width: image.size.width, height: image.size.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    /// Shows where the keyboard is.
    private func ring(_ place: Focus, _ frame: NSRect) {
        guard place == focus, hasKeyboard else { return }
        let path = NSBezierPath(roundedRect: frame.insetBy(dx: 2, dy: 2), xRadius: 5, yRadius: 5)
        Theme.current.color(.accent).withAlphaComponent(editing == nil ? 0.12 : 0).setFill()
        path.fill()
        Theme.current.color(.accent).setStroke()
        path.lineWidth = 1.5
        path.stroke()
    }

    private func announce() {
        guard window?.firstResponder === self else { return }
        let n = row(focus) ?? 0, entry = entries.indices.contains(n) ? entries[n].property : nil
        let words = switch focus {
        case .header: "Properties"
        case .add: "Add property"
        case .kind: draft?.choosing?.name ?? ""
        case .type: "Kind: \(kinds.indices.contains(n) ? kinds[n].name : "")"
        case .name: entry?.name ?? ""
        case .value: "\(entry?.name ?? ""): \(entry?.value.typed ?? "")"
        }
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [.announcement: words])
    }
}
