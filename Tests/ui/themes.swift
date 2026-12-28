import AppKit

func testThemes() throws {
    let suite = "ragstone-tests-\(getpid())"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let bundled = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Themes")
    let added = scratch.appendingPathComponent("Added")
    ThemeStore.shared = ThemeStore(defaults: defaults, bundled: bundled, imported: added)
    let store = ThemeStore.shared
    check(store.builtIn.map(\.name) == ["Plain", "High Contrast", "Manuscript", "Ragstone"], "built-in themes load: \(store.builtIn.map(\.name))")

    // Every built-in theme can be read in both modes.
    let modes = [NSAppearance(named: .aqua)!, NSAppearance(named: .darkAqua)!]
    for theme in store.builtIn.dropFirst() {
        for mode in modes {
            func contrast(_ a: ThemeColor, _ b: ThemeColor) -> Double {
                let (x, y) = (luminance(theme.color(a), mode), luminance(theme.color(b), mode))
                return (max(x, y) + 0.05) / (min(x, y) + 0.05)
            }
            for (a, b) in [(ThemeColor.text, ThemeColor.background), (.heading, .background), (.link, .background), (.missingLink, .background), (.secondary, .background),
                           (.codeText, .codeBackground), (.text, .highlight), (.text, .selection), (.text, .chrome), (.text, .sidebar)] {
                check(contrast(a, b) >= 4.5, "\(theme.name) \(mode.name.rawValue): \(a) on \(b) is \(contrast(a, b))")
            }
        }
    }

    main.use(notes)
    _ = main.sidebar(open: plan)
    let view = main.editor.textView
    func color(_ needle: String) -> NSColor? { view.textStorage!.attribute(.foregroundColor, at: (view.string as NSString).range(of: needle).location, effectiveRange: nil) as? NSColor }
    func font(_ needle: String) -> NSFont { view.textStorage!.attribute(.font, at: (view.string as NSString).range(of: needle).location, effectiveRange: nil) as! NSFont }
    for name in ["Ragstone", "Manuscript", "High Contrast"] {
        store.choose(name)
        for (mode, appearance) in zip(["light", "dark"], modes) {
            window.appearance = appearance
            snap("theme-\(name)-\(mode)")
        }
    }
    window.appearance = nil
    store.choose("Manuscript")
    check(font("A paragraph").pointSize == 17 && font("A paragraph").familyName != font("let beds").familyName, "fonts change in an open note")
    check(luminance(color("A paragraph")!, modes[0]) == luminance(Theme.current.color(.text), modes[0]), "colours change in an open note")
    check(ThemeStore(defaults: defaults, bundled: bundled, imported: added).current.name == "Manuscript", "the choice is remembered")

    // Importing
    let mine = scratch.appendingPathComponent("mine.json")
    func write(_ json: String) throws { try Data(json.utf8).write(to: mine) }
    try write(##"{"name":"Mine ../../x","font":{"size":900,"body":"No Such Font"},"dark":{"text":"#FFFFFF","background":"#000000"}}"##)
    try store.add(mine)
    check(Theme.current.name == "Mine ../../x" && Theme.current.size == 32, "imports, and limits sizes")
    check(try fm.contentsOfDirectory(atPath: added.path).count == 1, "a name cannot choose where the file goes")
    check(luminance(Theme.current.color(.text), modes[0]) == luminance(.textColor, modes[0]), "with no light colours, light mode is plain")
    try store.add(mine)
    check(store.added.count == 1, "importing again replaces it")
    for (json, why) in [("not json", "not JSON"), (##"{"name":"A","light":{"text":"#000000"}}"##, "no background"), (##"{"name":"A","light":{"text":"red","background":"#FFFFFF"}}"##, "bad colour"),
                        (##"{"name":"A","light":{"text":"#000000","background":"#FFFFFF","image":"https://x.y"}}"##, "unknown key"), (#"{"name":"Plain"}"#, "built-in name"), (#"{"name":" "}"#, "no name"),
                        (#"{"name":"A","x":""# + String(repeating: "a", count: Theme.maxBytes) + "\"}", "too large")] {
        try write(json)
        do { try store.add(mine); check(false, "should refuse: \(why)") } catch { check(!error.localizedDescription.isEmpty, "explains \(why)") }
    }
    check(Theme.current.name == "Mine ../../x", "a refused theme changes nothing")
    try store.remove("Mine ../../x")
    check(Theme.current.name == "Plain" && store.added.isEmpty, "removing goes back to Plain")
    check(store.source(of: "Plain").flatMap { try? Theme(json: $0) } != nil, "there is always a file to start from")
}

func luminance(_ color: NSColor, _ appearance: NSAppearance) -> Double {
    var c = NSColor.black
    appearance.performAsCurrentDrawingAppearance { c = color.usingColorSpace(.sRGB)! }
    func linear(_ v: CGFloat) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722 * linear(c.blueComponent)
}
