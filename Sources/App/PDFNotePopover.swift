import AppKit

/// A small box for writing the text of a note on a PDF.
final class PDFNotePopover: NSObject, NSWindowDelegate {
    private var box: SideWindow?
    private var finish: (() -> Void)?

    var isOpen: Bool { finish != nil }

    /// Calls `done` with the text once, when the box is closed in any way but `cancel`.
    func edit(_ text: String, at spot: NSRect, of view: NSView, done: @escaping (String) -> Void) {
        close()
        guard let parent = view.window else { return }
        let size = NSSize(width: 280, height: 130), theme = Theme.drawbridge, field = PrivateTextView(frame: NSRect(origin: .zero, size: size))
        field.harden()
        field.allowsUndo = true
        field.font = .systemFont(ofSize: 13)
        field.textColor = theme.color(.text)
        field.insertionPointColor = theme.color(.text)
        field.drawsBackground = false
        field.autoresizingMask = .width
        field.textContainerInset = NSSize(width: 8, height: 10)
        field.string = text
        field.setAccessibilityLabel("Note")
        let scroll = NSScrollView(frame: field.frame)
        scroll.documentView = field
        scroll.drawsBackground = false
        scroll.useOwnScroller()

        let new = SideWindow(holding: scroll)
        new.appearance = parent.appearance
        new.onCancel = { [weak self] in self?.close() }
        new.delegate = self
        new.setFrame(OpenMenu.frame(size, beside: parent.convertToScreen(view.convert(spot, to: nil)), isInner: false, on: parent.screen?.visibleFrame), display: true)
        finish = { done(field.string) }
        box = new
        parent.addChildWindow(new, ordered: .above)
        new.makeFirstResponder(field)
        new.makeKeyAndOrderFront(nil)
    }

    func commit() {
        let last = finish
        finish = nil
        last?()
    }

    func cancel() {
        finish = nil
        close()
    }

    private func close() {
        commit()
        guard let old = box else { return }
        box = nil
        old.delegate = nil
        let parent = old.parent
        parent?.removeChildWindow(old)
        old.orderOut(nil)
        parent?.makeKey()
    }

    /// A click elsewhere is the end of it.
    func windowDidResignKey(_ notification: Notification) { DispatchQueue.main.async { [weak self] in self?.close() } }
}
