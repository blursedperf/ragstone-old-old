import AppKit

/// A small box for writing the text of a note on a PDF.
final class PDFNotePopover: NSObject, NSPopoverDelegate {
    private var popover: NSPopover?
    private var finish: (() -> Void)?

    var isOpen: Bool { finish != nil }

    /// Calls `done` with the text once, when the box is closed in any way but `cancel`.
    func edit(_ text: String, at spot: NSRect, of view: NSView, done: @escaping (String) -> Void) {
        commit()
        popover?.close()
        let field = PrivateTextView(frame: NSRect(x: 0, y: 0, width: 260, height: 120))
        field.harden()
        field.allowsUndo = true
        field.font = .systemFont(ofSize: 13)
        field.textContainerInset = NSSize(width: 6, height: 8)
        field.string = text
        field.setAccessibilityLabel("Note")
        let scroll = NSScrollView(frame: field.frame)
        scroll.documentView = field
        scroll.hasVerticalScroller = true
        let holder = NSViewController()
        holder.view = scroll

        let box = NSPopover()
        box.contentViewController = holder
        box.contentSize = scroll.frame.size
        box.behavior = .transient
        box.delegate = self
        finish = { done(field.string) }
        popover = box
        box.show(relativeTo: spot, of: view, preferredEdge: .maxY)
        field.window?.makeFirstResponder(field)
    }

    func commit() {
        let last = finish
        finish = nil
        last?()
    }

    func cancel() {
        finish = nil
        popover?.close()
        popover = nil
    }

    func popoverWillClose(_ notification: Notification) {
        if (notification.object as? NSPopover) === popover { commit() }
    }
}
