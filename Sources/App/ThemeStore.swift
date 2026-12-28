import AppKit

/// The themes there are, and the one in use. Themes that come with the app are inside it,
/// and imported ones are copied into the app's own container.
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

    private(set) var current = Theme.plain
    private(set) var builtIn: [Theme] = []
    private(set) var added: [Theme] = []
    private let defaults: UserDefaults
    private let bundled, imported: URL?

    init(defaults: UserDefaults, bundled: URL?, imported: URL?) {
        self.defaults = defaults
        self.bundled = bundled
        self.imported = imported
        builtIn = [.plain] + Self.read(bundled).map(\.theme)
        reload()
    }

    private func reload() {
        added = Self.read(imported).map(\.theme).filter { theme in !builtIn.contains { $0.name == theme.name } }
        let name = defaults.string(forKey: "theme")
        current = (builtIn + added).first { $0.name == name } ?? .plain
    }

    private static func read(_ folder: URL?) -> [(url: URL, theme: Theme)] {
        guard let folder, let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.pathExtension == "json" }.compactMap { url in
            (try? Theme(json: NoteIO.readData(url, limit: Theme.maxBytes))).map { (url, $0) }
        }.sorted { $0.theme.name.localizedStandardCompare($1.theme.name) == .orderedAscending }
    }

    // MARK: Choosing

    func choose(_ name: String) {
        defaults.set(name, forKey: "theme")
        reload()
        NotificationCenter.default.post(name: Self.changed, object: nil)
    }

    var mode: Mode {
        get { defaults.string(forKey: "themeMode").flatMap(Mode.init) ?? .system }
        set {
            defaults.set(newValue.rawValue, forKey: "themeMode")
            applyMode()
        }
    }

    func applyMode() { NSApp.appearance = mode.appearance }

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
        choose(theme.name)
    }

    func remove(_ name: String) throws {
        for item in Self.read(imported) where item.theme.name == name { try FileManager.default.removeItem(at: item.url) }
        choose(current.name == name ? Theme.plain.name : current.name)
    }

    /// The file behind a theme, to start a new one from. Plain has none, so it gives a built-in one.
    func source(of name: String) -> Data? {
        let all = Self.read(bundled) + Self.read(imported)
        return (all.first { $0.theme.name == name } ?? all.first).flatMap { try? NoteIO.readData($0.url, limit: Theme.maxBytes) }
    }
}
