import AppKit

/// A window in the Drawbridge's colours: menus, lists of suggestions, dialogs and settings.
protocol ChromeWindow: NSWindow {}

extension NSView {
    /// The colours for where this view is: the Drawbridge's in what lies over the page, and otherwise the page's.
    var theme: Theme { window is ChromeWindow ? .drawbridge : .current }
}

/// Holds a menu or a list over the page. It never takes the keyboard.
final class PopupPanel: PointerPanel, ChromeWindow {
    init(_ view: NSView) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        acceptsMouseMovedEvents = true
        animationBehavior = .none
        isReleasedWhenClosed = false
        contentView = PopupBack(view)
    }

    override var canBecomeKey: Bool { false }

    /// Puts it over a window, fading in unless the Mac is set to reduce motion.
    func show(_ frame: NSRect, over window: NSWindow) {
        setFrame(frame, display: true)
        guard parent == nil else { return }
        let fades = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        alphaValue = fades ? 0 : 1
        window.addChildWindow(self, ordered: .above)
        guard fades else { return }
        NSAnimationContext.runAnimationGroup {
            $0.duration = 0.1
            animator().alphaValue = 1
        }
    }

    func hide() {
        parent?.removeChildWindow(self)
        orderOut(nil)
    }
}

/// The surface of a menu, a list or a dialog: one colour, a line round it and round corners.
final class PopupBack: NSView {
    static let corner: CGFloat = 6
    private let content: NSView

    init(_ content: NSView) {
        self.content = content
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Self.corner
        layer?.masksToBounds = true
        layer?.borderWidth = 1
        addSubview(content)
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    @objc private func themeChanged() { needsDisplay = true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.backgroundColor = Theme.drawbridge.color(.sidebar).withAlphaComponent(1).cgColor
        layer?.borderColor = Theme.drawbridge.color(.line).cgColor
    }

    override func layout() {
        super.layout()
        content.frame = bounds
    }
}
