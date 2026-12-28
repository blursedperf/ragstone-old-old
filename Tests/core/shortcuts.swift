func testShortcuts() {
    let s = Shortcut("E", [.command, .shift])
    check(s.saved == "shift+cmd+e" && s.symbols == "⇧⌘E" && Shortcut(saved: s.saved) == s, "saves and loads")
    check(Shortcut(saved: "ctrl+tab") == Shortcut("tab", .control) && Shortcut(saved: "cmd++") == Shortcut("+") && Shortcut(saved: "f5") == Shortcut("f5", []), "named keys")
    for bad in ["", "e", "shift+e", "opt+e", "cmd+", "cmd+zz", "cmd+\n", "cmd+tab", "shift+cmd+4", "cmd+left", "shift+cmd+/", "space", "cmd+\u{F700}", String(repeating: "cmd+", count: 50)] {
        check(Shortcut(saved: bad) == nil, "refuses “\(bad)”")
    }
}
