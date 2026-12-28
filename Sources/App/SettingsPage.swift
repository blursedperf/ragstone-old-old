import AppKit

/// A page of settings: a name with a line about it on the left, and controls on the right.
class SettingsPage: NSView {
    private struct Row { var name: PlannerText, about: PlannerText?, under: NSView?, controls: [NSView], top: CGFloat = 0 }
    private static let side: CGFloat = 210, gap: CGFloat = 24, pad: CGFloat = 13

    private var rows: [Row] = []
    private var made = 0, left: CGFloat = 0, right: CGFloat = 0
    /// Its rows are new, and need placing.
    var onChange: () -> Void = {}

    init() { super.init(frame: .zero) }
    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    /// For each page to add its own.
    func addRows() {}

    /// Makes the controls again, to show what is set now. The keyboard stays where it was.
    final func fill() {
        let key = window.flatMap { _ in PlannerStops.focused(in: self)?.key }
        subviews.forEach { $0.removeFromSuperview() }
        (rows, made) = ([], 0)
        addRows()
        needsDisplay = true
        onChange()
        if let key, let stop = PlannerStops.inside(self).first(where: { $0.key == key }) { window?.makeFirstResponder(stop) }
    }

    // MARK: Parts, for the pages

    func add(_ name: String, _ controls: NSView..., about: String = "", under: NSView? = nil) {
        let row = Row(name: PlannerText(name, size: 13), about: about.isEmpty ? nil : PlannerText(about, size: 12, .regular, .secondary), under: under, controls: controls)
        for control in controls where !(control is PlannerButton) { ((control as? PlannerFieldBox)?.field ?? control).setAccessibilityLabel(name) }
        for view in [row.name, row.about, under].compactMap({ $0 }) + controls { addSubview(view) }
        rows.append(row)
    }

    private func key() -> String {
        made += 1
        return "control:\(made)"
    }

    func popUp(_ choices: [String], _ chosen: Int?, _ change: @escaping (Int) -> Void) -> DropDown { DropDown(key(), choices, chosen: chosen ?? 0, change) }
    func toggle(_ isOn: Bool, _ change: @escaping (Bool) -> Void) -> Switch { Switch(key(), isOn, change) }

    func button(_ title: String, _ run: @escaping () -> Void) -> PlannerButton {
        let button = PlannerButton(key(), title, run: run)
        button.pad = 12
        return button
    }

    /// What was typed is used on Return, or when the keyboard goes elsewhere. False puts back what was there.
    func field(_ text: String, _ hint: String, _ change: @escaping (String) -> Bool) -> PlannerFieldBox {
        var saved = text
        let use = { (field: PlannerField) in
            guard field.stringValue != saved else { return }
            if change(field.stringValue) { saved = field.stringValue } else {
                NSSound.beep()
                field.stringValue = saved
            }
        }
        let field = PlannerField(key(), hint, text, label: "", done: use)
        field.onEnd = { [weak field] in field.map(use) }
        return PlannerFieldBox(field)
    }

    // MARK: Placing

    /// Places everything in a column, and returns its height.
    func fit(_ width: CGFloat, at left: CGFloat) -> CGFloat {
        (self.left, right) = (left, left + width)
        var y: CGFloat = 4
        for n in rows.indices {
            let row = rows[n]
            rows[n].top = y
            y += Self.pad
            let widths = row.controls.map { $0 is DropDown || $0 is PlannerFieldBox ? Self.side : $0.intrinsicContentSize.width }
            let all = max(Self.side, widths.reduce(0, +) + CGFloat(max(0, widths.count - 1)) * 8), room = width - all - Self.gap
            // Its name is level with the middle of the control.
            let line: CGFloat = 28, name = row.name.fit(room)
            row.name.frame = NSRect(x: left, y: y + max(0, (line - name) / 2).rounded(), width: room, height: name)
            var x = right - (widths.reduce(0, +) + CGFloat(max(0, widths.count - 1)) * 8)
            for (control, width) in zip(row.controls, widths) {
                let height = control is Switch || control is PlannerText ? control.intrinsicContentSize.height > 0 ? control.intrinsicContentSize.height : 20 : line
                control.frame = NSRect(x: x, y: y + ((line - height) / 2).rounded(), width: width, height: height)
                x += width + 8
            }
            var bottom = row.name.frame.maxY
            if let about = row.about {
                let height = about.fit(room)
                about.frame = NSRect(x: left, y: bottom + 2, width: room, height: height)
                bottom += 2 + height
            }
            if let under = row.under {
                under.frame = NSRect(x: left, y: bottom + 6, width: min(room, under.intrinsicContentSize.width), height: under.intrinsicContentSize.height)
                bottom = under.frame.maxY
            }
            y = max(y + line, bottom) + Self.pad
        }
        needsDisplay = true
        return y
    }

    override func draw(_ dirtyRect: NSRect) {
        theme.color(.hairline).setFill()
        for row in rows.dropFirst() { NSRect(x: left, y: row.top, width: right - left, height: 1).fill() }
    }
}
