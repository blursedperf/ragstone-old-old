import AppKit

/// The Settings window: its pages down the left, and the chosen one beside them. Changes are made at once, and saved in
/// the app's own container.
final class SettingsWindowController: NSWindowController {
    private weak var main: MainWindowController?
    private(set) lazy var view = SettingsView([
        ("Appearance", "paintpalette", AppearancePage()), ("Drawbridge", "sidebar.left", DrawbridgePage { [weak self] in self?.main?.drawbridge }),
        ("Planner", "calendar", PlannerSettingsPage()), ("Daily Notes", "sun.max", DailyNotesPage { [weak self] in self?.main }), ("Citations", "text.quote", CitationsPage()), ("Files", "folder", FilesPage()), ("Security", "lock", SecurityPage()),
    ])

    init() {
        let window = SideWindow("Settings", NSSize(width: 820, height: 580), least: NSSize(width: 620, height: 360))
        super.init(window: window)
        window.contentView = view
        window.onCancel = { [weak window] in window?.performClose(nil) }
        window.center()
        NotificationCenter.default.addObserver(self, selector: #selector(closing), name: NSWindow.willCloseNotification, object: window)
    }

    required init?(coder: NSCoder) { nil }

    func show(_ main: MainWindowController) {
        self.main = main
        view.choose(view.chosen)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Uses what was being typed.
    @objc private func closing() { window?.makeFirstResponder(nil) }
}

/// The parts of the Settings window.
final class SettingsView: NSView {
    private static let side: CGFloat = 190, top: CGFloat = 36, pad: CGFloat = 32
    let pages: [SettingsPage]
    private let tabs: [SettingsTab], scroll = NSScrollView(), title = PlannerText("Settings", size: 13, .semibold)
    private(set) var chosen = 0

    init(_ pages: [(name: String, symbol: String, page: SettingsPage)]) {
        self.pages = pages.map(\.page)
        var choose: (Int) -> Void = { _ in }
        tabs = pages.enumerated().map { n, page in SettingsTab(page.name, page.symbol) { choose(n) } }
        super.init(frame: NSRect(x: 0, y: 0, width: 820, height: 580))
        choose = { [weak self] in self?.choose($0) }
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.useOwnScroller()
        for view in tabs + [title, scroll] as [NSView] { addSubview(view) }
        for page in self.pages { page.onChange = { [weak self] in self?.needsLayout = true } }
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    @objc private func themeChanged() {
        needsDisplay = true
        for tab in tabs { tab.needsDisplay = true }
        title.needsDisplay = true
        guard window?.isVisible == true else { return }
        // Once the control that changed it is done.
        DispatchQueue.main.async { [weak self] in self.map { $0.pages[$0.chosen].fill() } }
    }

    func choose(_ n: Int) {
        window?.makeFirstResponder(nil)
        let isNew = n != chosen || scroll.documentView == nil
        chosen = n
        for (k, tab) in tabs.enumerated() { tab.isOn = k == n }
        pages[n].fill()
        scroll.documentView = pages[n]
        needsLayout = true
        layoutSubtreeIfNeeded()
        if isNew { pages[n].scroll(.zero) }
        window?.makeFirstResponder(tabs[n])
    }

    override func layout() {
        super.layout()
        title.frame = NSRect(x: 84, y: 0, width: Self.side - 90, height: 32)
        for (n, tab) in tabs.enumerated() { tab.frame = NSRect(x: 0, y: Self.top + 4 + CGFloat(n) * 30, width: Self.side - 9, height: 28) }
        scroll.frame = NSRect(x: Self.side, y: Self.top, width: bounds.width - Self.side, height: bounds.height - Self.top)
        let page = pages[chosen], width = min(scroll.frame.width - 2 * Self.pad, 720)
        page.frame = NSRect(x: 0, y: 0, width: scroll.frame.width, height: max(page.fit(width, at: Self.pad) + Self.pad, scroll.frame.height))
    }

    override func draw(_ dirtyRect: NSRect) {
        let theme = theme, side = NSRect(x: 0, y: 0, width: Self.side, height: bounds.height)
        theme.color(.sidebar).withAlphaComponent(1).setFill()
        bounds.fill()
        theme.blend(.text, 0.04, into: .sidebar).setFill()
        side.fill()
        theme.color(.hairline).setFill()
        NSRect(x: side.maxX - 1, y: 0, width: 1, height: bounds.height).fill()
    }
}

/// The name of a page, with a bar at its left when it is the one shown.
private final class SettingsTab: NSButton, PlannerStop, PointerView {
    let key: String
    private let symbol: String, run: () -> Void
    var isOn = false { didSet { needsDisplay = true; setAccessibilityValue(isOn) } }

    init(_ name: String, _ symbol: String, _ run: @escaping () -> Void) {
        (key, self.symbol, self.run) = ("tab:" + name, symbol, run)
        super.init(frame: .zero)
        title = name
        isBordered = false
        focusRingType = .none
        target = self
        action = #selector(pressed)
        setAccessibilityRole(.radioButton)
        setAccessibilitySubrole(.tabButtonSubrole)
        setAccessibilityLabel(name)
    }

    required init?(coder: NSCoder) { nil }
    @objc private func pressed() { run() }
    func pointer(at point: NSPoint, command: Bool) -> NSCursor? { .pointingHand }
    override var acceptsFirstResponder: Bool { true }
    override func becomeFirstResponder() -> Bool {
        needsDisplay = true
        // Going to one with the arrows shows it.
        if !isOn { run() }
        return true
    }
    override func resignFirstResponder() -> Bool { needsDisplay = true; return true }
    override func keyDown(with event: NSEvent) { nextResponder?.keyDown(with: event) }

    override func draw(_ dirtyRect: NSRect) {
        let theme = theme, words = PlannerLook.text(title, PlannerLook.font(13, isOn ? .medium : .regular), theme.color(isOn ? .text : .secondary))
        if isOn {
            theme.color(.accent).setFill()
            NSRect(x: 0, y: 3, width: 3, height: bounds.height - 6).fill()
            let isHeld = window?.firstResponder === self
            theme.blend(.accent, isHeld ? 0.2 : 0.1, into: .sidebar).setFill()
            NSBezierPath(roundedRect: NSRect(x: 9, y: 0, width: bounds.width - 9, height: bounds.height), xRadius: 4, yRadius: 4).fill()
        }
        PlannerLook.draw(symbol: symbol, in: NSRect(x: 18, y: 0, width: 16, height: bounds.height), size: 12, theme.color(isOn ? .accent : .secondary))
        words.draw(at: NSPoint(x: 42, y: ((bounds.height - words.size().height) / 2).rounded()))
    }
}
