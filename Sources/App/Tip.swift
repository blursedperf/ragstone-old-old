import AppKit

private var tipKey = 0

extension NSView {
    /// What it is for, shown when the pointer rests on it. In place of `toolTip`, which the system draws its own way.
    var tip: String? {
        get { objc_getAssociatedObject(self, &tipKey) as? String }
        set {
            objc_setAssociatedObject(self, &tipKey, newValue, .OBJC_ASSOCIATION_COPY_NONATOMIC)
            setAccessibilityHelp(newValue)
        }
    }
}

/// Shows the tip of what the pointer rests on, in the theme's colours.
final class Tip {
    static let shared = Tip()
    private weak var view: NSView?
    private var panel: PopupPanel?, timer: Timer?, hidden = Date.distantPast
    var shown: String? { panel == nil ? nil : view?.tip }

    /// Call with each event of a window.
    static func follow(_ event: NSEvent, in window: NSWindow) {
        switch event.type {
        case .mouseMoved, .mouseEntered: if NSApp.isActive, OpenMenu.current == nil { shared.rest(on: view(at: event.type == .mouseMoved ? event.locationInWindow : window.mouseLocationOutsideOfEventStream, in: window)) }
        case .leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown, .scrollWheel: shared.hide()
        default: break
        }
    }

    /// The nearest thing there that has a tip.
    static func view(at place: NSPoint, in window: NSWindow) -> NSView? {
        var view = window.contentView?.superview?.hitTest(place)
        while let now = view, now.tip?.isEmpty != false { view = now.superview }
        return view
    }

    private func rest(on new: NSView?) {
        guard new !== view else { return }
        let isNext = panel != nil || Date().timeIntervalSince(hidden) < 0.3
        hide()
        view = new
        guard new != nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: isNext ? 0.1 : 0.7, repeats: false) { [weak self] _ in self?.show(at: NSEvent.mouseLocation) }
    }

    func hide() {
        timer?.invalidate()
        timer = nil
        if panel != nil { hidden = Date() }
        panel?.hide()
        panel = nil
        view = nil
    }

    private var place: NSRect? { view.flatMap { view in view.window.map { $0.convertToScreen(view.convert(view.visibleRect, to: nil)) } } }

    private func show(at mouse: NSPoint) {
        guard let view, let text = view.tip, let window = view.window, window.isVisible, let place, place.contains(mouse) else { return hide() }
        open(text, below: place.height > 40 ? NSRect(x: mouse.x, y: mouse.y - 14, width: 0, height: 20) : NSRect(x: mouse.x, y: place.minY, width: 0, height: place.height), over: window)
        // Nothing says so when the pointer leaves the app, or when what it was on goes.
        timer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            guard let self, NSApp.isActive, self.place?.contains(NSEvent.mouseLocation) == true, self.view?.isHiddenOrHasHiddenAncestor == false else { self?.hide(); return }
        }
    }

    @discardableResult
    func open(_ text: String, below place: NSRect, over window: NSWindow) -> PopupPanel {
        let words = TipText(text), size = words.frame.size, new = PopupPanel(words)
        new.ignoresMouseEvents = true
        new.appearance = window.appearance
        let spot = NSRect(x: place.minX - min(20, size.width / 2), y: place.minY, width: 1, height: place.height)
        new.show(OpenMenu.frame(size, beside: spot, isInner: false, on: (window.screen ?? .main)?.visibleFrame), over: window)
        panel = new
        return new
    }
}

private final class TipText: NSView {
    private let text: String
    private var words: NSAttributedString { PlannerLook.text(text, PlannerLook.font(11), theme.color(.text), wraps: true) }

    init(_ text: String) {
        self.text = text
        super.init(frame: .zero)
        let size = words.boundingRect(with: NSSize(width: 300, height: 600), options: .usesLineFragmentOrigin).size
        frame.size = NSSize(width: size.width.rounded(.up) + 17, height: size.height.rounded(.up) + 10)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) { words.draw(with: bounds.insetBy(dx: 8, dy: 5), options: .usesLineFragmentOrigin) }
}
