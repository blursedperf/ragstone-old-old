import AppKit

/// Dialogs, Settings, tips and the controls in them, in the theme's colours.
func testDialogs() throws {
    ThemeStore.shared = ThemeStore(defaults: Session.defaults, bundled: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Themes"), imported: scratch.appendingPathComponent("Themes"))
    main.use(notes)
    _ = main.open(plan)
    spin()
    func shot(_ panel: NSWindow, _ name: String) {
        spin(0.1)
        let content = panel.contentView!.superview ?? panel.contentView!
        content.layoutSubtreeIfNeeded()
        let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
        content.cacheDisplay(in: content.bounds, to: rep)
        try! rep.representation(using: .png, properties: [:])!.write(to: scratch.appendingPathComponent(name + ".png"))
    }
    func key(_ key: String, _ held: NSEvent.ModifierFlags = [], in window: NSWindow) {
        let responder = window.firstResponder!
        responder.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: held, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: 0)!)
    }
    func stops(_ window: NSWindow) -> [PlannerStop] { PlannerStops.inside(window.contentView!) }
    func focus(_ window: NSWindow) -> String { PlannerStops.focused(in: window.contentView!)?.key ?? "-" }

    // Asking for a name
    var named: String?
    main.ask("Rename “Garden plan”", "Rename", "Garden plan") { named = $0 }
    guard let sheet = window.attachedSheet as? SideWindow else { return check(false, "a sheet of our own") }
    check(focus(sheet) == "name" && sheet.firstResponder is PrivateTextView, "starts in the field, with the hardened editor")
    shot(sheet, "160-rename")
    (sheet.firstResponder as! NSTextView).insertText("Beds", replacementRange: NSRange(location: 0, length: 11))
    key("\t", in: sheet)
    check(focus(sheet) == "button:0", "Tab goes to the buttons: \(focus(sheet))")
    key("\t", in: sheet); key("\t", in: sheet)
    check(focus(sheet) == "name", "and round again: \(focus(sheet))")
    sheet.firstResponder!.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    spin(0.2)
    check(named == "Beds" && window.attachedSheet == nil, "Return does it: \(named ?? "-")")
    named = nil
    main.ask("Rename", "Rename", "x") { named = $0 }
    window.attachedSheet!.firstResponder!.doCommand(by: #selector(NSResponder.cancelOperation(_:)))
    spin(0.2)
    check(named == nil && window.attachedSheet == nil, "Escape does not")

    // A new note
    main.newNote(nil)
    let new = window.attachedSheet as! SideWindow
    shot(new, "161-new-note")
    let folder = stops(new).first { $0.key == "folder" } as! DropDown
    folder.performClick(nil)
    check(OpenMenu.current?.list.items.map(\.title) == ["Top folder", "Projects", "Projects/Garden"], "folders to choose from: \(OpenMenu.current?.list.items.map(\.title) ?? [])")
    let menu = OpenMenu.current!
    menu.press(1, in: 0)
    check(folder.title == "Projects" && folder.accessibilityValue() as? String == "Projects", "chosen")
    new.makeFirstResponder(folder)
    key("\u{F701}", in: new)
    check(focus(new) == "template", "the arrows go between them: \(focus(new))")
    key("\u{1B}", in: new)
    spin(0.2)
    check(window.attachedSheet == nil, "closes")

    // Answers that wait
    func answer(_ dialog: Dialog, _ name: String, _ press: @escaping (SideWindow) -> Void) -> Int {
        let timer = Timer(timeInterval: 0.2, repeats: false) { _ in
            let content = dialog.window.contentView!, rep = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
            content.cacheDisplay(in: content.bounds, to: rep)
            try! rep.representation(using: .png, properties: [:])!.write(to: scratch.appendingPathComponent(name + ".png"))
            press(dialog.window)
        }
        RunLoop.main.add(timer, forMode: .modalPanel)
        return dialog.run()
    }
    func conflict() -> Dialog { Dialog("“Garden plan.md” was changed by another app", "You also have unsaved changes. Which version do you want to keep?", buttons: [("Keep Mine", .prominent), ("Use Version on Disk", .warning), ("Decide Later", .plain)]) }
    check(answer(conflict(), "162-conflict") { $0.onAccept() } == 0, "Return is the first")
    check(answer(conflict(), "162-conflict") { window in (stops(window).first { $0.key == "button:1" } as! PlannerButton).performClick(nil) } == 1, "a click on another")
    ThemeStore.shared.choose("Reedlight Day", dark: false)
    ThemeStore.shared[.darkDrawbridgeInLight] = true
    window.appearance = NSAppearance(named: .aqua)
    check(answer(conflict(), "163-conflict-walnut") { key("\u{1B}", in: $0) } == 2, "Escape is the last")
    weak var gone: Dialog?
    autoreleasepool { let dialog = conflict(); gone = dialog }
    check(gone == nil, "nothing is left behind")

    // Settings
    let settings = SettingsWindowController()
    settings.show(main)
    let panel = settings.window!
    panel.appearance = NSAppearance(named: .aqua)
    for n in settings.view.pages.indices { settings.view.choose(n); shot(panel, "164-settings-\(n)") }
    settings.view.choose(0)
    check(focus(panel) == "tab:Appearance", "starts on the page's name")
    key("\u{F701}", in: panel)
    check(settings.view.chosen == 1, "↓ goes to the next page")
    settings.view.choose(0)
    let page = settings.view.pages[0]
    let toggle = PlannerStops.inside(page).compactMap { $0 as? Switch }.first!, was = ThemeStore.shared[.plainHeadings]
    panel.makeFirstResponder(toggle)
    key(" ", in: panel)
    spin(0.1)
    check(ThemeStore.shared[.plainHeadings] != was, "a switch")
    check(focus(panel) == toggle.key && PlannerStops.focused(in: page) !== toggle, "drawn afresh with the keyboard still on it: \(focus(panel))")
    let mode = PlannerStops.inside(page).compactMap { $0 as? DropDown }.first!
    mode.performClick(nil)
    OpenMenu.current?.press(2, in: 0)
    spin(0.1)
    check(ThemeStore.shared.mode == .dark, "a drop-down")
    ThemeStore.shared.mode = .system
    spin(0.1)
    settings.view.choose(3)
    let name = PlannerStops.inside(settings.view.pages[3]).compactMap { $0 as? PlannerField }.first { $0.stringValue == "YYYY-MM-DD" }!
    panel.makeFirstResponder(name)
    (panel.firstResponder as! NSTextView).insertText("nonsense", replacementRange: NSRange(location: 0, length: 10))
    panel.makeFirstResponder(nil)
    check(name.stringValue == "YYYY-MM-DD", "what can't be used is put back: \(name.stringValue)")
    settings.close()

    // A PDF's bar, and tips
    main.content.pdf.choose(.highlight)
    let button = PlannerButton("x", "", symbol: "plus", .bare, tip: "New tab (⌘T)") {}
    button.frame = NSRect(x: 300, y: 300, width: 26, height: 26)
    window.contentView!.addSubview(button)
    check(Tip.view(at: button.convert(NSPoint(x: 13, y: 13), to: nil), in: window) === button && button.accessibilityHelp() == "New tab (⌘T)", "finds the tip")
    button.removeFromSuperview()
    shot(Tip.shared.open("Close tab (⌘W)", below: NSRect(x: 300, y: 300, width: 20, height: 20), over: window), "165-tip")
    Tip.shared.hide()

    // Nothing of the system's is left in these.
    let stock = [NSPopUpButton.self, NSSegmentedControl.self, NSSearchField.self] as [AnyClass]
    func all(_ view: NSView) -> [NSView] { view.subviews.flatMap { [$0] + all($0) } }
    check(!(NSApp.windows + [panel]).flatMap { $0.contentView.map(all) ?? [] }.contains { view in stock.contains { view.isKind(of: $0) } }, "no stock controls")
    window.appearance = nil
}
