import AppKit

/// The themes there are, and the ones in use: one for light mode and one for dark. Themes that
/// come with the app are inside it, and imported ones are copied into the app's own container.
final class ThemeStore {
    static let changed = Notification.Name("themeChanged")
    static var shared = ThemeStore(
        defaults: .standard,
        bundled: Bundle.main.resourceURL?.appendingPathComponent("Themes"),
        imported: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("Ragstone/Themes"))

    enum Mode: String, CaseIterable {
        case system, light, dark
        var title: String { self == .system ? "Match System" : rawValue.capitalized }
        var appearance: NSAppearance? {
            switch self {
            case .system: nil
            case .light: NSAppearance(named: .aqua)
            case .dark: NSAppearance(named: .darkAqua)
            }
        }
    }

    /// Choices that go with any theme. The raw values are the settings' names.
    enum Option: String, CaseIterable {
        case plainHeadings, darkDrawbridgeInLight, lightDrawbridgeInDark
    }

    private(set) var light = Theme.system
    private(set) var dark = Theme.system
    /// What is on screen, for the page and for the Drawbridge.
    private(set) var current = Theme.system
    private(set) var drawbridge = Theme.system
    private(set) var builtIn: [Theme] = []
    private(set) var added: [Theme] = []
    private let defaults: UserDefaults
    private let bundled, imported: URL?
    private var watch: NSKeyValueObservation?

    init(defaults: UserDefaults, bundled: URL?, imported: URL?) {
        self.defaults = defaults
        self.bundled = bundled
        self.imported = imported
        builtIn = [.system] + Self.read(bundled).map(\.theme)
        reload()
        // Colours follow the mode by themselves, but fonts and tabs don't.
        watch = NSApplication.shared.observe(\.effectiveAppearance) { [weak self] _, _ in
            DispatchQueue.main.async { self?.modeChanged() }
        }
    }

    private var isDark: Bool { NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    private func modeChanged() {
        let old = current.name
        combine()
        if current.name != old { NotificationCenter.default.post(name: Self.changed, object: nil) }
    }

    private func reload() {
        added = Self.read(imported).map(\.theme).filter { theme in !builtIn.contains { $0.name == theme.name } }
        // "theme" is from before each mode had its own.
        func chosen(_ key: String, _ usual: String, dark: Bool) -> Theme {
            let all = themes(dark: dark)
            for name in [defaults.string(forKey: key), defaults.string(forKey: "theme"), usual] {
                if let theme = all.first(where: { $0.name == name }) { return theme }
            }
            return .system
        }
        light = chosen("lightTheme", "Plain Light", dark: false)
        dark = chosen("darkTheme", "Plain Dark", dark: true)
        combine()
    }

    private func combine() {
        var shown = isDark ? dark : light
        shown.tabs.shape = tabShape ?? shown.tabs.shape
        current = Theme(shown, light: headings(light.light), dark: headings(dark.dark))
        drawbridge = Theme(shown, light: DrawbridgeColors.light(light, isDark: self[.darkDrawbridgeInLight]),
                           dark: DrawbridgeColors.dark(dark, isLight: self[.lightDrawbridgeInDark], light))
    }

    /// Takes the colour out of headings, if that is wanted.
    private func headings(_ palette: Palette?) -> Palette? {
        guard var palette, self[.plainHeadings] else { return palette }
        for level in 1...6 { palette[.heading(level)] = palette[.text] }
        return palette
    }

    private static func read(_ folder: URL?) -> [(url: URL, theme: Theme)] {
        guard let folder, let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.pathExtension == "json" }.compactMap { url in
            (try? Theme(json: NoteIO.readData(url, limit: Theme.maxBytes))).map { (url, $0) }
        }.sorted { $0.theme.name.localizedStandardCompare($1.theme.name) == .orderedAscending }
    }

    // MARK: Choosing

    /// The themes with colours for a mode.
    func themes(dark: Bool) -> [Theme] { (builtIn + added).filter { $0.has(dark: dark) } }

    /// Uses a theme in light mode, in dark mode, or in every mode it has colours for.
    func choose(_ name: String, dark: Bool? = nil) {
        for isDark in [false, true] where (dark ?? isDark) == isDark && themes(dark: isDark).contains(where: { $0.name == name }) {
            defaults.set(name, forKey: isDark ? "darkTheme" : "lightTheme")
        }
        changed()
    }

    subscript(option: Option) -> Bool {
        get { defaults.bool(forKey: option.rawValue) }
        set {
            defaults.set(newValue, forKey: option.rawValue)
            changed()
        }
    }

    /// Nil leaves it to the theme.
    var tabShape: TabStyle.Shape? {
        get { defaults.string(forKey: "tabShape").flatMap(TabStyle.Shape.init) }
        set {
            defaults.set(newValue?.rawValue, forKey: "tabShape")
            changed()
        }
    }

    var mode: Mode {
        get { defaults.string(forKey: "themeMode").flatMap(Mode.init) ?? .system }
        set {
            defaults.set(newValue.rawValue, forKey: "themeMode")
            applyMode()
            changed()
        }
    }

    func applyMode() { NSApp.appearance = mode.appearance }

    private func changed() {
        reload()
        NotificationCenter.default.post(name: Self.changed, object: nil)
    }

    // MARK: Adding and removing

    /// Copies a theme in and uses it. One with the same name is replaced.
    func add(_ file: URL) throws {
        guard let imported else { return }
        let data = try NoteIO.readData(file, limit: Theme.maxBytes)
        let theme = try Theme(json: data)
        guard !builtIn.contains(where: { $0.name == theme.name }) else { throw ThemeError("“\(theme.name)” is the name of a built-in theme. Give yours another name.") }
        try FileManager.default.createDirectory(at: imported, withIntermediateDirectories: true)
        let old = Self.read(imported).first { $0.theme.name == theme.name }?.url
        // Our own file name, so nothing in the theme decides where it is written.
        try NoteIO.write(data, to: old ?? imported.appendingPathComponent(UUID().uuidString + ".json"))
        reload()
        choose(theme.name)
    }

    func remove(_ name: String) throws {
        for item in Self.read(imported) where item.theme.name == name { try FileManager.default.removeItem(at: item.url) }
        changed()
    }

    /// The file behind a theme, to start a new one from. The system's has none, so it gives a built-in one.
    func source(of name: String) -> Data? {
        let all = Self.read(bundled) + Self.read(imported)
        return (all.first { $0.theme.name == name } ?? all.first).flatMap { try? NoteIO.readData($0.url, limit: Theme.maxBytes) }
    }
}
