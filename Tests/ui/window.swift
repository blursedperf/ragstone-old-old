import AppKit

/// The bars, the Drawbridge as a sidebar, changing files from the Coffer, and Settings.
func testWindow() throws {
    let drawbridge = main.drawbridge, field = drawbridge.view.field, top = main.layout.top, bottom = main.layout.bottom
    func file(_ path: String) -> URL { notes.appendingPathComponent(path) }
    func exists(_ path: String) -> Bool { fm.fileExists(atPath: file(path).path) }
    func key(_ command: Selector) { _ = drawbridge.control(field, textView: PrivateTextView(), doCommandBy: command) }
    func pick(_ title: String) {
        drawbridge.show(keeping: drawbridge.titles.firstIndex(of: title) ?? -1)
        check(drawbridge.selected?.title == title, "finds \(title) in \(drawbridge.titles)")
    }
    let tab = #selector(NSResponder.insertTab(_:)), escape = #selector(NSResponder.cancelOperation(_:))
    main.use(notes)
    wait(4) { main.indexer!.index.notes.count == 3 }
    check(main.open(plan), "opens")
    spin()

    // The bars
    check(window.toolbar == nil && top.frame.maxY == window.contentView!.bounds.maxY && top.frame.height >= TopBar.height, "a bar in place of the title bar: \(top.frame)")
    let frameView = window.contentView!.superview!
    check(frameView.hitTest(frameView.convert(NSPoint(x: top.button.bounds.midX, y: 10), from: top.button)) === top.button, "clicks reach the button behind the title bar")
    check(top.button.keys == "⌘J" && abs(top.button.frame.midX - top.bounds.midX) <= 1, "the button, in the middle, with its shortcut")
    top.button.performClick(nil)
    check(drawbridge.isOpen && !drawbridge.isDocked && top.button.symbol == "chevron.up", "it opens the Drawbridge")
    drawbridge.close()
    check(bottom.folder.title == "Notes" && bottom.count.stringValue.contains("words") && bottom.due.title == "No tasks due", "bottom bar: \(bottom.count.stringValue)")
    check(bottom.settings.action == #selector(AppDelegate.showSettings(_:)) && frameView.hitTest(frameView.convert(NSPoint(x: 5, y: 5), from: bottom.settings)) === bottom.settings, "the cog")
    snap("22-window")

    // As a sidebar
    window.makeFirstResponder(main.editor.textView)
    drawbridge.show(.coffer)
    drawbridge.move(to: .left)
    if !drawbridge.isOpen { main.toggleDrawbridge(nil) }
    spin()
    check(field.window === window && drawbridge.isDocked && drawbridge.isOpen, "moves into the window")
    check(drawbridge.dock.frame.minX == 0 && main.panes.view.frame.minX == drawbridge.dock.frame.width && drawbridge.dock.frame.width == 260, "at the left: \(drawbridge.dock.frame) \(main.panes.view.frame)")
    window.makeFirstResponder(main.editor.textView)
    main.toggleDrawbridge(nil)
    check(drawbridge.isOpen && drawbridge.hasKeyboard && field.currentEditor() === drawbridge.editor, "the shortcut goes to it first, in its hardened editor")
    drawbridge.type(">bold")
    check(drawbridge.titles.contains("Bold"), "commands are still about the note: \(drawbridge.titles)")
    drawbridge.type("tools")
    drawbridge.accept()
    check(main.editor.note?.lastPathComponent == "Tools.md" && drawbridge.isOpen && !drawbridge.hasKeyboard && field.stringValue.isEmpty, "stays when a note is chosen, which gets the keyboard")
    check(drawbridge.rows.contains { if case .result(let r) = $0 { r.title == "Projects" } else { false } }, "and shows the slab again")
    snap("23-sidebar")
    let number = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0, context: nil, characters: "2", charactersIgnoringModifiers: "2", isARepeat: false, keyCode: 19)!
    _ = drawbridge.view.performKeyEquivalent(with: number)
    check(drawbridge.slab == .coffer, "numbers are for tabs while the note has the keyboard")
    main.toggleDrawbridge(nil)
    check(drawbridge.view.performKeyEquivalent(with: number) && drawbridge.slab == .outline, "and for slabs in the Drawbridge")
    key(escape)
    check(drawbridge.isOpen && window.firstResponder === main.editor.textView, "Escape goes back to the note")
    main.toggleDrawbridge(nil)
    main.toggleDrawbridge(nil)
    spin()
    check(!drawbridge.isOpen && drawbridge.dock.frame.width == 34 && window.firstResponder === main.editor.textView, "the shortcut again folds it: \(drawbridge.dock.frame)")
    snap("24-folded")
    drawbridge.dock.onChoose(.tasks)
    check(drawbridge.isOpen && drawbridge.slab == .tasks, "a button on the strip opens its slab")
    drawbridge.move(to: .right)
    spin()
    check(drawbridge.dock.frame.maxX == window.contentView!.bounds.maxX && main.panes.view.frame.minX == 0, "at the right")
    check(DrawbridgeController.savedPosition() == .right, "is remembered")
    drawbridge.move(to: .top)
    check(!drawbridge.isDocked && field.window !== window && main.panes.view.frame.width == window.contentView!.bounds.width || drawbridge.dock.superview == nil, "and back to a tray")

    // Files, from the Coffer
    drawbridge.show(.coffer)
    pick("Projects")
    key(tab)
    check(drawbridge.titles == ["[Projects]", "New Note Here", "New Folder Here…", "Rename…", "Move To…", "Move to Trash", "Show in Finder"], "a folder: \(drawbridge.titles)")
    pick("New Note Here")
    drawbridge.accept()
    spin()
    func button(_ title: String, in view: NSView) -> NSButton? { (view as? NSButton)?.title == title ? view as? NSButton : view.subviews.lazy.compactMap { button(title, in: $0) }.first }
    window.attachedSheet?.contentView.flatMap { button("Make", in: $0) }?.performClick(nil)
    spin()
    check(main.editor.note == file("Projects/Untitled.md") && window.attachedSheet == nil, "makes a note in it")
    main.rename(file("Projects/Untitled.md"), to: "Tools")
    check(exists("Projects/Untitled.md") && window.attachedSheet != nil, "won't replace a file, and says so")
    window.attachedSheet.map { window.endSheet($0) }
    main.rename(file("Projects/Untitled.md"), to: "Spade")
    wait(4) { main.indexer!.index.paths.contains("Projects/Spade.md") }
    drawbridge.open(over: window)
    drawbridge.reveal("Projects")
    pick("Spade")
    key(#selector(NSResponder.moveRight(_:)))
    pick("Move To…")
    drawbridge.accept()
    check(drawbridge.titles == ["[Move Spade.md to]", "Notes", "Projects/Garden"], "where it can go: \(drawbridge.titles)")
    pick("Projects/Garden")
    drawbridge.accept()
    check(exists("Projects/Garden/Spade.md") && !exists("Projects/Spade.md") && main.editor.note == file("Projects/Garden/Spade.md"), "moves, and its tab follows")
    main.move("Projects", into: "Projects/Garden")
    check(exists("Projects/Garden/Spade.md") && window.attachedSheet != nil, "a folder can't go inside itself")
    window.attachedSheet.map { window.endSheet($0) }
    check(drawbridge.search()!.actions(forFile: "Projects/Garden/Spade.md").results.map(\.title) == ["Open", "New Note Beside It", "New Folder Beside It…", "Rename…", "Move To…", "Pin", "Move to Trash", "Show in Finder"], "a file")

    // Settings
    let settings = SettingsWindowController()
    settings.show(main)
    let pages = settings.window!.contentViewController as! NSTabViewController
    for (n, item) in pages.tabViewItems.enumerated() {
        pages.selectedTabViewItemIndex = n
        spin(0.1)
        check(item.viewController!.view.fittingSize.height > 60, "\(item.label) has something on it")
        shot(settings.window!, "25-settings-\(item.label)")
    }
    settings.close()
}
