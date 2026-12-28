import AppKit

/// Where a property's name or value is typed. There is one for each note, which goes from field to field.
final class PropertyEditor: PrivateTextView {
    var onLeave: () -> Void = {}
    /// What is typed is undone here until it is saved.
    let undo = UndoManager()

    static func make() -> PropertyEditor {
        let editor = PropertyEditor(frame: .zero)
        editor.harden()
        editor.drawsBackground = false
        editor.allowsUndo = true
        editor.isVerticallyResizable = false
        editor.textContainerInset = .zero
        editor.textContainer?.lineFragmentPadding = 0
        editor.clipsToBounds = true
        return editor
    }

    func fill(_ text: String, _ theme: Theme) {
        let shown = PropertiesLayout.text(text, theme.color(.text), theme)
        textStorage?.setAttributedString(shown)
        typingAttributes = PropertiesLayout.text("x", theme.color(.text), theme).attributes(at: 0, effectiveRange: nil)
        insertionPointColor = theme.color(.text)
        selectedTextAttributes = [.backgroundColor: theme.color(.selection)]
        undo.removeAllActions()
        setSelectedRange(NSRange(location: string.utf16.count, length: 0))
    }

    /// A value is on one line.
    override func paste(_ sender: Any?) {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        insertText(text.split(whereSeparator: \.isNewline).joined(separator: " "), replacementRange: selectedRange())
    }

    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        if ok { onLeave() }
        return ok
    }
}
