import AppKit

func testShortcuts() throws {
    let suite = "ragstone-test-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = ShortcutStore(defaults)
    func command(_ id: String) -> Command { CommandList.all.first { $0.id == id }! }
    let bold = command("editor:toggle-bold"), italic = command("editor:toggle-italic"), zoom = command("app:zoom")

    // The list itself
    let ids = CommandList.all.map(\.id), given = CommandList.all.compactMap(\.shortcut)
    check(Set(ids).count == ids.count && Set(given).count == given.count, "no command or shortcut is there twice")
    check(CommandList.all.allSatisfy { $0.isFixed || $0.shortcut?.problem == nil }, "every default can be typed in again")

    // The menu bar follows the store
    let menu = MainMenu(store)
    func item(_ c: Command) -> NSMenuItem { menu.bar.items.flatMap { $0.submenu!.items }.first { $0.identifier?.rawValue == c.id }! }
    check(menu.bar.items.map(\.title) == ["Ragstone", "File", "Edit", "Insert", "Format", "Table", "View", "Day", "Panes", "Window"], "menus")
    check(item(bold).keyEquivalent == "b" && item(bold).keyEquivalentModifierMask == .command && item(command("app:tab-3")).isHidden, "items")
    check(item(command("app:next-tab")).keyEquivalent == "\t" && item(command("editor:find-next")).tag == Int(NSFindPanelAction.next.rawValue), "keys and tags")
    store.set(Shortcut("k", [.command, .option]), for: zoom)
    check(item(zoom).keyEquivalent == "k" && item(zoom).keyEquivalentModifierMask == [.command, .option], "a new shortcut reaches the menu")
    store.set(Shortcut("b"), for: italic)
    check(store.shortcut(for: bold) == nil && item(bold).keyEquivalent.isEmpty && item(italic).keyEquivalent == "b", "taking one leaves the other without")
    store.set(Shortcut("c"), for: bold)
    store.set(Shortcut("j"), for: command("app:quit"))
    check(store.shortcut(for: bold) == nil && store.shortcut(for: "app:quit") == Shortcut("q"), "fixed ones stay")

    // Kept for next time, unless the saved settings make no sense
    let again = ShortcutStore(defaults)
    check(again.shortcut(for: italic) == Shortcut("b") && again.shortcut(for: bold) == nil && again.shortcut(for: zoom)?.symbols == "⌥⌘K", "saved")
    defaults.set(["editor:toggle-bold": "cmd+c", "editor:toggle-italic": "x", "app:zoom": "cmd+j", "app:save": "cmd+j", "app:quit": "cmd+j", "odd": "cmd+p"], forKey: "shortcuts")
    let odd = ShortcutStore(defaults)
    let now = CommandList.all.compactMap { odd.shortcut(for: $0) }
    check(Set(now).count == now.count && odd.shortcut(for: bold) == Shortcut("b") && odd.shortcut(for: italic) == Shortcut("i") && odd.shortcut(for: "app:quit") == Shortcut("q"), "damaged settings")
    store.restoreAll()
    check(item(bold).keyEquivalent == "b" && !store.hasChanges && ShortcutStore(defaults).shortcut(for: italic) == Shortcut("i"), "restore all")

    // Typing one in the window
    let panel = ShortcutsWindowController(store)
    func key(_ code: UInt16, _ flags: NSEvent.ModifierFlags, _ typed: String) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: panel.window!.windowNumber, context: nil,
                         characters: typed, charactersIgnoringModifiers: typed, isARepeat: false, keyCode: code)!
    }
    var asked: [String] = [], answer = false
    panel.confirmTaking = { asked.append("\($0.symbols) \($1.title)"); return answer }
    panel.record(bold)
    panel.press(key(0, [], "a"))
    check(panel.recording?.id == bold.id, "a letter alone is refused")
    panel.press(key(8, .command, "c"))
    check(panel.recording?.id == bold.id, "a fixed one is refused")
    panel.press(key(47, [.command, .shift], ">"))
    check(panel.recording == nil && store.shortcut(for: bold) == Shortcut(".", [.command, .shift]), "Shift does not change the key: \(store.shortcut(for: bold)?.symbols ?? "none")")
    panel.record(bold)
    panel.press(key(34, .command, "i"))
    check(asked == ["⌘I Italic"] && store.shortcut(for: italic) == Shortcut("i"), "asks before taking one: \(asked)")
    answer = true
    panel.record(bold)
    panel.press(key(34, .command, "i"))
    check(store.shortcut(for: bold) == Shortcut("i") && store.shortcut(for: italic) == nil, "takes it")
    panel.record(bold)
    panel.press(key(51, [], "\u{7F}"))
    check(store.shortcut(for: bold) == nil, "Delete clears")
    panel.record(bold)
    panel.press(key(53, [], "\u{1B}"))
    check(panel.recording == nil && store.shortcut(for: bold) == nil, "Escape keeps")

    // The menu really acts on a shortcut with Shift and punctuation
    final class Target: NSObject { var hits = 0; @objc func hit(_ sender: Any?) { hits += 1 } }
    let target = Target(), test = NSMenu(title: "x"), bar = NSMenu(), equals = Shortcut("=", [.command, .shift])
    test.autoenablesItems = false
    let entry = test.addItem(withTitle: "x", action: #selector(Target.hit), keyEquivalent: equals.keyEquivalent)
    entry.keyEquivalentModifierMask = equals.flags
    entry.target = target
    bar.addItem(withTitle: "x", action: nil, keyEquivalent: "").submenu = test
    NSApp.mainMenu = bar
    // Made by the system, as a keyboard's are, but never sent to it.
    let press = CGEvent(keyboardEventSource: nil, virtualKey: 24, keyDown: true)!
    press.flags = [.maskCommand, .maskShift]
    let event = NSEvent(cgEvent: press)!
    check(Shortcut(event) == equals, "reads a real key press")
    check(bar.performKeyEquivalent(with: event) && target.hits == 1, "⇧⌘= works from the menu")

    // The look of it
    store.set(Shortcut("k", [.command, .option]), for: zoom)
    panel.record(italic)
    let content = panel.window!.contentView!
    content.layoutSubtreeIfNeeded()
    spin(0.1)
    let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
    content.cacheDisplay(in: content.bounds, to: rep)
    try rep.representation(using: .png, properties: [:])!.write(to: scratch.appendingPathComponent("12-shortcuts.png"))
    let all = panel.table.numberOfRows
    panel.search.stringValue = "⌥⌘k"
    panel.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification))
    check(all == CommandList.all.count - 9 && panel.table.numberOfRows == 1, "search by shortcut: \(panel.table.numberOfRows) of \(all)")

    // The index is there once a folder is open, and follows changes
    main.use(notes)
    wait(3) { main.indexer!.index.notes.count == 3 }
    check(main.indexer!.index.backlinks(to: "Projects/Tools.md") == [.init(note: "Garden plan.md", line: 24)], "indexes the folder: \(main.indexer!.index.backlinks(to: "Projects/Tools.md"))")
    try Data("#fresh".utf8).write(to: notes.appendingPathComponent("New.md"))
    wait(4) { main.indexer!.index.notes(tagged: "fresh") == ["New.md"] }
    check(main.indexer!.index.notes(tagged: "fresh") == ["New.md"], "follows changes")
}
