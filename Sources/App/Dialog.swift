import AppKit

/// Asks or tells something, in the theme's colours: a title, some words, any controls, and buttons.
final class Dialog: NSObject {
    /// Holds a control, with its name to the left if it has one.
    struct Row { var name = "", control: NSView }

    let window: SideWindow
    private let titles: [String]
    private var isModal = false

    /// The first button is on the right. Return presses the one that stands out, and Escape the last.
    init(_ title: String, _ text: String = "", rows: [Row] = [], buttons: [(String, PlannerButton.Look)] = [("OK", .prominent)]) {
        titles = buttons.map(\.0)
        var press: (Int) -> Void = { _ in }
        let made = buttons.enumerated().map { n, button in PlannerButton("button:\(n)", button.0, button.1) { press(n) } }
        let view = DialogView(title, text, rows, made)
        window = SideWindow(holding: view)
        super.init()
        window.title = title
        window.setAccessibilitySubrole(.dialog)
        press = { [weak self] in self?.finish($0) }
        let usual = buttons.firstIndex { $0.1 == .prominent } ?? 0
        window.onAccept = { press(usual) }
        window.onCancel = { press(buttons.count - 1) }
        for row in rows { (row.control as? PlannerFieldBox)?.field.onSubmit = { press(usual) } }
        let first = rows.first?.control
        window.initialFirstResponder = (first as? PlannerFieldBox)?.field ?? first ?? made[usual]
    }

    /// Something that went wrong, or something to know.
    static func tell(_ title: String, _ text: String = "", over window: NSWindow?) {
        let dialog = Dialog(title, text)
        if let window { dialog.show(over: window) } else { dialog.run() }
    }

    /// Hangs from a window, which can't be used until it is answered. `done` gets the button's place.
    func show(over parent: NSWindow, _ done: @escaping (Int) -> Void = { _ in }) {
        OpenMenu.current?.close()
        window.appearance = parent.appearance
        let count = titles.count
        window.makeFirstResponder(window.initialFirstResponder)
        // This is kept until then, as nothing else has it.
        parent.beginSheet(window) { [self] answer in
            window.orderOut(nil)
            let n = answer.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
            if (0..<count).contains(n) { done(n) }
        }
    }

    /// Waits for an answer.
    @discardableResult
    func run() -> Int {
        OpenMenu.current?.close()
        let over = NSApp.mainWindow ?? NSApp.windows.first { $0.isVisible && $0 is PointerWindow }, room = over?.frame ?? NSScreen.main?.visibleFrame ?? .zero
        window.appearance = over?.appearance
        window.setFrameOrigin(NSPoint(x: (room.midX - window.frame.width / 2).rounded(), y: (room.minY + room.height * 0.62 - window.frame.height / 2).rounded()))
        window.makeFirstResponder(window.initialFirstResponder)
        isModal = true
        let answer = NSApp.runModal(for: window)
        window.orderOut(nil)
        return max(0, min(titles.count - 1, answer.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue))
    }

    private func finish(_ n: Int) {
        let answer = NSApplication.ModalResponse(NSApplication.ModalResponse.alertFirstButtonReturn.rawValue + n)
        if isModal { NSApp.stopModal(withCode: answer) } else { window.sheetParent?.endSheet(window, returnCode: answer) }
    }
}

/// Lays a dialog out.
private final class DialogView: NSView {
    private static let pad: CGFloat = 20, width: CGFloat = 400, gap: CGFloat = 8

    init(_ title: String, _ text: String, _ rows: [Dialog.Row], _ buttons: [PlannerButton]) {
        super.init(frame: .zero)
        let inside = Self.width - 2 * Self.pad
        var y = Self.pad
        func put(_ view: NSView, _ frame: NSRect) {
            view.frame = frame
            addSubview(view)
        }
        let name = PlannerText(title, size: 15, .semibold, .heading), height = name.fit(inside)
        put(name, NSRect(x: Self.pad, y: y, width: inside, height: height))
        y += height
        if !text.isEmpty {
            let words = PlannerText(text, size: 13, .regular, .secondary), height = words.fit(inside)
            y += Self.gap
            put(words, NSRect(x: Self.pad, y: y, width: inside, height: height))
            y += height
        }
        let names = rows.map { PlannerText($0.name, size: 12, .regular, .secondary) }, side = names.map(\.width).max() ?? 0, start = side > 1 ? side + 12 : 0
        for (n, row) in rows.enumerated() {
            y += n == 0 ? 14 : Self.gap
            if !row.name.isEmpty {
                put(names[n], NSRect(x: Self.pad, y: y, width: side, height: DropDown.height))
                row.control.setAccessibilityLabel(row.name)
            }
            put(row.control, NSRect(x: Self.pad + start, y: y, width: inside - start, height: DropDown.height))
            y += DropDown.height
        }
        y += Self.pad
        var x = Self.width - Self.pad
        for button in buttons {
            button.pad = 14
            x -= max(72, button.width)
            put(button, NSRect(x: x, y: y, width: max(72, button.width), height: DropDown.height))
            x -= Self.gap
        }
        frame.size = NSSize(width: Self.width, height: y + DropDown.height + Self.pad)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
}
