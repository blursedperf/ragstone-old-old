import AppKit

func testThemes() throws {
    let suite = "ragstone-tests-\(getpid())"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let bundled = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Themes")
    let added = scratch.appendingPathComponent("Added")
    ThemeStore.shared = ThemeStore(defaults: defaults, bundled: bundled, imported: added)
    let store = ThemeStore.shared
    check(store.builtIn.count == 27 && store.builtIn[0].name == "System", "built-in themes load: \(store.builtIn.map(\.name))")
    check(try fm.contentsOfDirectory(atPath: bundled.path).count == 26, "every theme file can be read")
    check(store.light.name == "Ragstone" && store.dark.name == "Ragstone", "Ragstone is the usual theme")
    check(store.themes(dark: false).count == 15 && store.themes(dark: true).count == 16, "themes for each mode: \(store.themes(dark: false).count) \(store.themes(dark: true).count)")

    // Every built-in theme can be read in both modes.
    let modes = [NSAppearance(named: .aqua)!, NSAppearance(named: .darkAqua)!]
    for theme in store.builtIn.dropFirst() {
        for (isDark, mode) in zip([false, true], modes) where theme.has(dark: isDark) {
            let theme = Theme(theme, light: theme.light, dark: theme.dark)
            func contrast(_ a: ThemeColor, _ b: ThemeColor) -> Double {
                let (x, y) = (luminance(theme.color(a), mode), luminance(theme.color(b), mode))
                return (max(x, y) + 0.05) / (min(x, y) + 0.05)
            }
            for (a, b) in [(ThemeColor.text, ThemeColor.background), (.heading, .background), (.link, .background), (.missingLink, .background), (.secondary, .background),
                           (.codeText, .codeBackground), (.text, .highlight), (.text, .selection), (.text, .chrome), (.text, .sidebar), (.strong, .background), (.emphasis, .background), (.heading4, .background), (.buttonText, .button), (.onFill, .fill)] {
                check(contrast(a, b) >= 4.5, "\(theme.name) \(mode.name.rawValue): \(a) on \(b) is \(contrast(a, b))")
            }
        }
    }

    main.use(notes)
    _ = main.open( plan)
    let view = main.editor.textView
    func color(_ needle: String) -> NSColor? { view.textStorage!.attribute(.foregroundColor, at: (view.string as NSString).range(of: needle).location, effectiveRange: nil) as? NSColor }
    func font(_ needle: String) -> NSFont { view.textStorage!.attribute(.font, at: (view.string as NSString).range(of: needle).location, effectiveRange: nil) as! NSFont }
    for name in ["Ragstone", "Manuscript"] {
        store.choose(name)
        for (mode, appearance) in zip(["light", "dark"], modes) {
            window.appearance = appearance
            snap("theme-\(name)-\(mode)")
        }
    }
    // Reedlight's themes, and choosing for one mode alone
    store.choose("Reedlight Day")
    store.choose("Reedlight Night")
    check(store.light.name == "Reedlight Day" && store.dark.name == "Reedlight Night", "one for each mode")
    func hex(_ c: NSColor, _ mode: NSAppearance) -> String {
        var s = ""
        mode.performAsCurrentDrawingAppearance { let c = c.usingColorSpace(.sRGB)!; s = String(format: "#%02X%02X%02X", Int(round(c.redComponent * 255)), Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255))) }
        return s
    }
    check(hex(Theme.current.color(.topBar), modes[0]) == "#1C7430" && hex(Theme.current.color(.background), modes[1]) == "#0B1622", "their colours")
    check(hex(Theme.drawbridge.color(.sidebar), modes[0]) == "#F6FBF2" && hex(Theme.drawbridge.color(.sidebar), modes[1]) == "#302218", "the Drawbridge: light, and timber at night")
    store[.darkDrawbridgeInLight] = true
    check(hex(Theme.drawbridge.color(.sidebar), modes[0]) == "#503724" && hex(Theme.drawbridge.color(.accent), modes[0]) == "#F5C518", "walnut and gold by day")
    main.drawbridge.move(to: .left)
    if !main.drawbridge.isOpen { main.toggleDrawbridge(nil) }
    for (mode, appearance) in zip(["day", "night"], modes) {
        window.appearance = appearance
        snap("reedlight-\(mode)")
    }
    main.drawbridge.move(to: .top)
    main.drawbridge.close()
    store.choose("Dracula")
    check(store.light.name == "Reedlight Day" && store.dark.name == "Dracula", "a dark theme leaves light mode alone")
    store[.lightDrawbridgeInDark] = true
    check(hex(Theme.drawbridge.color(.sidebar), modes[1]) == "#F6FBF2", "a light Drawbridge at night")
    store[.plainHeadings] = true
    check(hex(Theme.current.color(.heading2), modes[0]) == hex(Theme.current.color(.text), modes[0]), "plain headings")
    for option in ThemeStore.Option.allCases { store[option] = false }
    check(Theme.current.tabs.shape == .joined, "joined tabs")
    store.tabShape = .pills
    check(Theme.current.tabs.shape == .pills, "a tab style of your own")
    store.tabShape = nil
    window.appearance = nil
    store.choose("Manuscript")
    check(font("A paragraph").pointSize == 17 && font("A paragraph").familyName != font("let beds").familyName, "fonts change in an open note")
    check(luminance(color("A paragraph")!, modes[0]) == luminance(Theme.current.color(.text), modes[0]), "colours change in an open note")
    check(ThemeStore(defaults: defaults, bundled: bundled, imported: added).light.name == "Manuscript", "the choice is remembered")

    // Importing
    let mine = scratch.appendingPathComponent("mine.json")
    func write(_ json: String) throws { try Data(json.utf8).write(to: mine) }
    try write(##"{"name":"Mine ../../x","font":{"size":900,"body":"No Such Font"},"tabs":{"style":"pills","corner":99,"height":1},"dark":{"text":"#FFFFFF","background":"#000000"}}"##)
    try store.add(mine)
    check(store.dark.name == "Mine ../../x" && store.dark.size == 32 && store.dark.tabs == TabStyle(shape: .pills, corner: 14, width: 200, height: 28), "imports, and limits sizes: \(store.dark.tabs)")
    check(try fm.contentsOfDirectory(atPath: added.path).count == 1, "a name cannot choose where the file goes")
    check(store.light.name == "Manuscript", "with no light colours, light mode keeps its theme")
    try store.add(mine)
    check(store.added.count == 1, "importing again replaces it")
    for (json, why) in [("not json", "not JSON"), (##"{"name":"A","light":{"text":"#000000"}}"##, "no background"), (##"{"name":"A","light":{"text":"red","background":"#FFFFFF"}}"##, "bad colour"),
                        (##"{"name":"A","light":{"text":"#000000","background":"#FFFFFF","image":"https://x.y"}}"##, "unknown key"), (##"{"name":"Plain Light","light":{"text":"#000000","background":"#FFFFFF"}}"##, "built-in name"), (#"{"name":"A"}"#, "no colours"),
                        (##"{"name":"A","tabs":{"style":"round"},"light":{"text":"#000000","background":"#FFFFFF"}}"##, "unknown tabs"), (#"{"name":" "}"#, "no name"),
                        (#"{"name":"A","x":""# + String(repeating: "a", count: Theme.maxBytes) + "\"}", "too large")] {
        try write(json)
        do { try store.add(mine); check(false, "should refuse: \(why)") } catch { check(!error.localizedDescription.isEmpty, "explains \(why)") }
    }
    check(store.dark.name == "Mine ../../x", "a refused theme changes nothing")
    try store.remove("Mine ../../x")
    check(store.dark.name == "Ragstone" && store.added.isEmpty, "removing goes back to the usual one")
    check(store.source(of: "System").flatMap { try? Theme(json: $0) } != nil, "there is always a file to start from")
}

func luminance(_ color: NSColor, _ appearance: NSAppearance) -> Double {
    var c = NSColor.black
    appearance.performAsCurrentDrawingAppearance { c = color.usingColorSpace(.sRGB)! }
    func linear(_ v: CGFloat) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
    return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722 * linear(c.blueComponent)
}
