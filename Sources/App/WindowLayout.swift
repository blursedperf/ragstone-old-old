import AppKit

/// Arranges the window: a bar at the top and the bottom, and between them the tabs, with the
/// Drawbridge at one side if that is where it is kept.
final class WindowLayout: NSViewController {
    let top = TopBar()
    let bottom = BottomBar()
    private let tabs: TabsController
    private let dock: DrawbridgeDock
    private let middle = NSStackView()

    init(tabs: TabsController, dock: DrawbridgeDock) {
        self.tabs = tabs
        self.dock = dock
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func loadView() {
        view = NSView(frame: NSRect(x: 0, y: 0, width: 1080, height: 720))
        addChild(tabs)
        middle.spacing = 0
        middle.distribution = .fill
        middle.alignment = .height
        middle.addArrangedSubview(tabs.view)
        for v in [middle, top, bottom] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
            v.leadingAnchor.constraint(equalTo: view.leadingAnchor).isActive = true
            v.trailingAnchor.constraint(equalTo: view.trailingAnchor).isActive = true
        }
        // As high as the title bar it lies behind, or its usual height when that is hidden.
        let usual = top.heightAnchor.constraint(equalToConstant: TopBar.height)
        usual.priority = .defaultLow
        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: view.topAnchor),
            top.bottomAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.topAnchor),
            top.heightAnchor.constraint(greaterThanOrEqualToConstant: TopBar.height),
            usual,
            middle.topAnchor.constraint(equalTo: top.bottomAnchor),
            middle.bottomAnchor.constraint(equalTo: bottom.topAnchor),
            bottom.heightAnchor.constraint(equalToConstant: BottomBar.height),
            bottom.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            tabs.view.widthAnchor.constraint(greaterThanOrEqualToConstant: 380),
        ])
    }

    func place(_ position: DrawbridgePosition) {
        dock.removeFromSuperview()
        guard position != .top else { return }
        dock.isRight = position == .right
        middle.insertArrangedSubview(dock, at: position == .left ? 0 : 1)
    }
}
