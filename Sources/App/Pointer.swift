import AppKit

/// A view that knows how the pointer looks over each part of it.
protocol PointerView: NSView {
    /// Nil leaves it to the view it is in.
    func pointer(at point: NSPoint, command: Bool) -> NSCursor?
}

/// Chooses how the pointer looks: a hand over what can be clicked, a bar over text, and otherwise an arrow. It asks the
/// view in front, because the text view would show a bar over everything that is drawn on top of it.
enum Pointer {
    /// How it should look at a point in a window. Nil where the system looks after it.
    static func at(_ place: NSPoint, in window: NSWindow, command: Bool = false) -> NSCursor? {
        guard let content = window.contentView, let frame = content.superview else { return nil }
        // Near the edges it changes the window's size.
        if window.styleMask.contains(.resizable), !frame.bounds.insetBy(dx: 5, dy: 5).contains(place) { return nil }
        guard let hit = frame.hitTest(place), hit.isDescendant(of: content) else { return hitsWindowButton(frame, place) ? .arrow : nil }
        var view: NSView? = hit
        while let now = view, now !== frame {
            if let known = now as? PointerView, let cursor = known.pointer(at: now.convert(place, from: nil), command: command) { return cursor }
            switch now {
            case is SafePDFView: return nil
            case is NSScroller: return .arrow
            case let text as NSTextView: return (text === hit || hit is NSTextInsertionIndicator) && text.isSelectable ? .iBeam : .arrow
            case let field as NSTextField where field.isEditable && field.isEnabled: return .iBeam
            case let button as NSButton: return button.isEnabled ? .pointingHand : .arrow
            default: view = now.superview
            }
        }
        return .arrow
    }

    private static func hitsWindowButton(_ frame: NSView, _ place: NSPoint) -> Bool { frame.hitTest(place) is NSButton }

    private static let events: Set<NSEvent.EventType> = [.mouseMoved, .cursorUpdate, .mouseEntered, .mouseExited, .leftMouseDown, .leftMouseUp, .scrollWheel, .flagsChanged]

    /// Call once a window has dealt with an event, so that this has the last word.
    static func follow(_ event: NSEvent, in window: NSWindow) {
        guard events.contains(event.type), NSApp.isActive, event.type == .leftMouseDown || NSEvent.pressedMouseButtons == 0,
              NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == window.windowNumber else { return }
        at(window.mouseLocationOutsideOfEventStream, in: window, command: event.modifierFlags.contains(.command))?.set()
    }
}

/// Looks after the pointer, and shows menus in the theme's colours.
class PointerWindow: NSWindow {
    override func sendEvent(_ event: NSEvent) {
        if OpenMenu.take(event, in: self) { return }
        super.sendEvent(event)
        Pointer.follow(event, in: self)
        Tip.follow(event, in: self)
        followCitations(event)
    }

    private func followCitations(_ event: NSEvent) {
        if event.type == .mouseMoved, NSApp.isActive, let hit = contentView?.superview?.hitTest(event.locationInWindow) as? EditorTextView { hit.cites?.rest(at: hit.convert(event.locationInWindow, from: nil)) }
        if event.type == .leftMouseDown || event.type == .keyDown { (firstResponder as? EditorTextView)?.cites?.box.close() }
    }
}

/// A panel of things to choose.
class PointerPanel: NSPanel {
    override func sendEvent(_ event: NSEvent) {
        if OpenMenu.take(event, in: self) { return }
        super.sendEvent(event)
        Pointer.follow(event, in: self)
        Tip.follow(event, in: self)
    }
}

/// A list whose rows are clicked.
class PointerTable: NSTableView, PointerView {
    var canClick: (Int) -> Bool = { _ in true }
    func pointer(at point: NSPoint, command: Bool) -> NSCursor? {
        let row = row(at: point)
        return row >= 0 && canClick(row) ? .pointingHand : .arrow
    }
}

// MARK: Each view

extension EditorTextView: PointerView {
    func pointer(at point: NSPoint, command: Bool) -> NSCursor? {
        // Things drawn over the text answer for themselves.
        guard let window, isSelectable, let hit = window.contentView?.superview?.hitTest(convert(point, to: nil)), hit === self || hit is NSTextInsertionIndicator else { return nil }
        let isBox = character(at: point).map { textStorage?.attribute(.mdCheckbox, at: $0, effectiveRange: nil) != nil } ?? false
        return isBox || link(at: point, command: command) != nil ? .pointingHand : .iBeam
    }
}

extension TabItemView: PointerView { func pointer(at point: NSPoint, command: Bool) -> NSCursor? { .pointingHand } }
extension MiniCalendar: PointerView { func pointer(at point: NSPoint, command: Bool) -> NSCursor? { day(at: point) == nil ? .arrow : .pointingHand } }
extension MonthCell: PointerView { func pointer(at point: NSPoint, command: Bool) -> NSCursor? { .pointingHand } }
extension PlannerFieldBox: PointerView { func pointer(at point: NSPoint, command: Bool) -> NSCursor? { .iBeam } }
extension DividerView: PointerView { func pointer(at point: NSPoint, command: Bool) -> NSCursor? { isRow ? .resizeLeftRight : .resizeUpDown } }

extension PlanItemView: PointerView {
    func pointer(at point: NSPoint, command: Bool) -> NSCursor? {
        look == .hours && item.isOwn && (point.y < Self.edge || point.y > bounds.height - Self.edge) ? .resizeUpDown : .pointingHand
    }
}

extension TableView: PointerView {
    func pointer(at point: NSPoint, command: Bool) -> NSCursor? {
        switch part(at: point) {
        case .row, .column: .openHand
        case .addRow, .addColumn: .pointingHand
        case nil: link(at: point, command: command) == nil ? .iBeam : .pointingHand
        }
    }
}
