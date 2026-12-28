import AppKit

/// A window of the app's own other than the main one: a dialog, Settings or Keyboard Shortcuts. Tab and the arrows go
/// between its controls, whatever the Mac's own setting for that is.
class SideWindow: PointerWindow, ChromeWindow {
    var onAccept: () -> Void = {}
    var onCancel: () -> Void = {}
    /// Fields here are typed in with a hardened editor too.
    private lazy var typing = PrivateTextView.forFields()

    /// With no title bar, it is only a surface with round corners.
    convenience init(holding view: NSView) {
        self.init(contentRect: NSRect(origin: .zero, size: view.frame.size), styleMask: [.borderless], backing: .buffered, defer: true)
        contentView = PopupBack(view)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        setUp()
    }

    /// With a title bar in the same colour as the rest.
    convenience init(_ title: String, _ size: NSSize, least: NSSize) {
        self.init(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
        self.title = title
        titlebarAppearsTransparent = true
        titleVisibility = .hidden
        titlebarSeparatorStyle = .none
        contentMinSize = least
        setUp()
    }

    private func setUp() {
        isRestorable = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
    }

    override var canBecomeKey: Bool { true }
    override func fieldEditor(_ create: Bool, for object: Any?) -> NSText? { typing }

    // MARK: Keys

    private var stops: [PlannerStop] { contentView.map(PlannerStops.inside)?.filter { ($0 as? NSControl)?.isEnabled != false } ?? [] }

    override func keyDown(with event: NSEvent) {
        let held = event.modifierFlags.intersection([.command, .option, .control])
        switch event.specialKey {
        case .tab? where held.isEmpty: move(event.modifierFlags.contains(.shift) ? -1 : 1)
        case .backTab?: move(-1)
        case .carriageReturn? where held.isEmpty, .enter? where held.isEmpty: onAccept()
        case let key? where held.isEmpty && PlannerStops.ways[key] != nil:
            guard let contentView, let from = PlannerStops.focused(in: contentView) else { return move(1) }
            if let next = PlannerStops.next(from: from, PlannerStops.ways[key]!, among: stops, in: contentView) { go(to: next) }
        default: if event.charactersIgnoringModifiers == "\u{1B}" { onCancel() } else { super.keyDown(with: event) }
        }
    }

    /// Escape and ⌘ with a full stop.
    override func cancelOperation(_ sender: Any?) { onCancel() }

    /// From a field that is being typed in.
    func take(_ command: Selector) -> Bool {
        switch command {
        case #selector(NSResponder.insertTab(_:)): move(1)
        case #selector(NSResponder.insertBacktab(_:)): move(-1)
        case #selector(NSResponder.cancelOperation(_:)): onCancel()
        default: return false
        }
        return true
    }

    private func move(_ step: Int) {
        guard let contentView, !stops.isEmpty else { return }
        let now = PlannerStops.focused(in: contentView), at = stops.firstIndex { $0 === now }
        go(to: stops[((at ?? (step > 0 ? -1 : 0)) + step + stops.count) % stops.count])
    }

    private func go(to stop: PlannerStop) {
        makeFirstResponder(stop)
        stop.scrollToVisible(stop.bounds.insetBy(dx: 0, dy: -12))
    }
}
