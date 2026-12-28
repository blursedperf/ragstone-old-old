import AppKit

final class AppearancePage: SettingsPage {
    private var store: ThemeStore { .shared }

    override func addRows() {
        let modes = ThemeStore.Mode.allCases
        add("Mode", popUp(modes.map(\.title), modes.firstIndex(of: store.mode)) { [weak self] in self?.store.mode = modes[$0] })
        for (name, isDark) in [("Light colours", false), ("Dark colours", true)] {
            let themes = store.themes(dark: isDark), chosen = isDark ? store.dark : store.light
            add(name, popUp(themes.map(\.name), themes.firstIndex { $0.name == chosen.name }) { [weak self] in
                self?.store.choose(themes[$0].name, dark: isDark)
            }, under: Swatches((isDark ? chosen.dark : chosen.light) ?? [:]))
        }
        add("Coloured headings", toggle(!store[.plainHeadings]) { [weak self] in self?.store[.plainHeadings] = !$0 }, about: "Off, headings are in the colour of the text.")
        let shapes: [TabStyle.Shape?] = [nil, .joined, .pills]
        add("Tabs", popUp(["As the theme", "Joined to the page", "Pills"], shapes.firstIndex(of: store.tabShape)) { [weak self] in self?.store.tabShape = shapes[$0] })
        add("Tabs above loose pages", toggle(Session.defaults.bool(forKey: TabsController.stripKey)) {
            Session.defaults.set($0, forKey: TabsController.stripKey)
            NotificationCenter.default.post(name: ThemeStore.changed, object: nil)
        }, about: "Off, the pages’ spines are their tabs. Looseleaf Tabs in the Panes menu lays a pane’s tabs side by side.")
        add("Drawbridge in light mode", popUp(["Light, as the theme", "Dark"], store[.darkDrawbridgeInLight] ? 1 : 0) { [weak self] in self?.store[.darkDrawbridgeInLight] = $0 == 1 },
            about: "Menus, dialogs and this window match it. Dark uses the theme’s own colours for it, such as Reedlight Day’s walnut.")
        add("Drawbridge in dark mode", popUp(["Dark, as the theme", "Light"], store[.lightDrawbridgeInDark] ? 1 : 0) { [weak self] in self?.store[.lightDrawbridgeInDark] = $0 == 1 })
        add("Your own themes", button("Import…") { ThemeMenu.shared.importTheme() }, button("Save a Copy to Edit…") { ThemeMenu.shared.exportTheme() }, about: "A theme is a small file of colours, fonts and tab sizes.")
    }
}

/// A row of the colours in a theme.
private final class Swatches: NSView {
    private let colors: [NSColor]

    init(_ palette: Palette) {
        let roles: [ThemeColor] = [.background, .chrome, .topBar, .text, .accent, .heading, .heading2, .heading3, .heading4, .heading5, .strong, .codeText]
        colors = roles.compactMap { palette[$0] }
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { nil }
    override var intrinsicContentSize: NSSize { NSSize(width: colors.count * 22, height: colors.isEmpty ? 0 : 18) }

    override func draw(_ dirtyRect: NSRect) {
        for (n, color) in colors.enumerated() {
            let chip = NSBezierPath(roundedRect: NSRect(x: CGFloat(n) * 22 + 0.5, y: 0.5, width: 17, height: 17), xRadius: 3, yRadius: 3)
            color.setFill()
            chip.fill()
            theme.color(.line).setStroke()
            chip.stroke()
        }
    }
}

final class DrawbridgePage: SettingsPage {
    private let drawbridge: () -> DrawbridgeController?

    init(_ drawbridge: @escaping () -> DrawbridgeController?) {
        self.drawbridge = drawbridge
        super.init()
    }

    required init?(coder: NSCoder) { nil }

    override func addRows() {
        let all = DrawbridgePosition.allCases
        add("Where it is", popUp(all.map(\.title), drawbridge()?.position.tag) { [weak self] in self?.drawbridge()?.move(to: all[$0]) },
            about: "A tray comes down over the page and goes when you are done. A sidebar stays, and can be folded to a strip or made wider by dragging its edge.")
        add("Shortcuts", button("Keyboard Shortcuts…") { NSApp.sendAction(#selector(AppDelegate.showShortcuts(_:)), to: nil, from: nil) })
    }
}

final class FilesPage: SettingsPage {
    override func addRows() {
        add("Coffer", button("Open Folder as Coffer…") { NSApp.sendAction(#selector(AppDelegate.chooseFolder(_:)), to: nil, from: nil) }, about: "Ragstone can read and change only the folders you open as Coffers. To switch, click the Coffer’s name at the top of the window.")
        add("Templates folder", field(FolderSettings.current.templates, Template.folder) {
            guard let folder = FolderSettings.folder($0) else { return false }
            FolderSettings.change { $0.templates = folder.isEmpty ? Template.folder : folder }
            return true
        }, about: "Notes in it are templates, for new notes and in the / menu. {{title}}, {{date}}, {{time}} and {{date:D MMMM YYYY}} are filled in, and {{cursor}} is where the caret goes.")
    }
}

final class SecurityPage: SettingsPage {
    override func addRows() {
        add("Secure keyboard entry", toggle(UserDefaults.standard.bool(forKey: AppDelegate.secureInputKey)) { _ in NSApp.sendAction(#selector(AppDelegate.toggleSecureInput(_:)), to: nil, from: nil) },
            about: "While Ragstone is in front, other apps can’t watch what you type.")
        add("Network", PlannerText("None", size: 13, .regular, .secondary, right: true), about: "Ragstone has no permission to use the network, and macOS enforces that.")
    }
}
