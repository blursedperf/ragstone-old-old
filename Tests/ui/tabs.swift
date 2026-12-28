import AppKit

func testTabs() throws {
    let tabs = main.tabs
    func file(_ path: String) -> URL { notes.appendingPathComponent(path) }
    let tools = file("Projects/Tools.md"), beds = file("Projects/Garden/Beds.md"), twin = file("Tools.md")
    func names() -> [String] { tabs.tabs.map { $0.file?.lastPathComponent ?? "-" } }
    func open(_ url: URL) -> Bool { main.sidebar(open: url) }
    func type(_ text: String) {
        let v = main.editor.textView
        window.makeFirstResponder(v)
        v.insertText(text, replacementRange: NSRange(location: v.string.utf16.count, length: 0))
        spin()
    }
    try Data("twin".utf8).write(to: twin)
    main.use(notes)
    sidebar.outline.expandItem(nil, expandChildren: true)

    // Opening
    check(open(tools) && names() == ["Tools.md"], "opens in the empty tab")
    check(open(plan) && open(beds), "opens more")
    check(names() == ["Tools.md", "Garden plan.md", "Beds.md"] && tabs.selected == 2, "new tabs follow this one: \(names())")
    check(open(tools) && tabs.selected == 0 && tabs.tabs.count == 3, "goes to the tab that has the file")
    check(window.title == "Tools" && sidebar.outline.item(atRow: sidebar.outline.selectedRow).map { ($0 as! FileNode).url } == tools, "title and sidebar follow the tab")
    check(TabLabel.labels(for: [tools, twin, beds, nil], root: notes).map(\.title) == ["Tools – Projects", "Tools – Notes", "Beds", "New Tab"], "same names are told apart")
    check(tabs.tabs.map { $0.view.isHidden } == [false, true, true], "one tab shows")
    snap("9-tabs")

    // Each tab keeps its text, place and undo history.
    type("one")
    tabs.select(2)
    type("two")
    let bedsView = main.editor.textView
    check(window.firstResponder === bedsView, "focus follows the tab")
    window.firstResponder!.tryToPerform(Selector(("undo:")), with: nil)
    spin()
    check(bedsView.string == "x" && tabs.tabs[0].editor.textView.string == "# Tools\none", "undo stays in its own tab: \(bedsView.string)")
    tabs.step(1)
    check(tabs.selected == 0 && window.firstResponder === main.editor.textView, "goes round the end")
    window.firstResponder!.tryToPerform(Selector(("undo:")), with: nil)
    check(main.editor.textView.string == "# Tools\n", "undo survives switching")
    type("kept")
    tabs.select(1)
    spin(1)
    check(disk(tools) == "# Tools\nkept", "a background tab saves itself")

    // Moving
    tabs.move(0, to: 2)
    check(names() == ["Garden plan.md", "Beds.md", "Tools.md"] && tabs.current.file == plan, "move: \(names())")
    let bar = window.contentView!.firstDescendant(TabBarView.self)!
    let first = bar.items[0]
    func mouse(_ kind: NSEvent.EventType, _ x: CGFloat) -> NSEvent {
        NSEvent.mouseEvent(with: kind, location: bar.convert(NSPoint(x: x, y: 15), to: nil), modifierFlags: [], timestamp: 0,
                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    first.mouseDown(with: mouse(.leftMouseDown, 50))
    for x in stride(from: 60, through: 50 + first.frame.width * 1.2, by: 20) { first.mouseDragged(with: mouse(.leftMouseDragged, x)) }
    first.mouseUp(with: mouse(.leftMouseUp, 50 + first.frame.width * 1.2))
    check(names() == ["Beds.md", "Garden plan.md", "Tools.md"] && tabs.current.file == plan && tabs.selected == 1, "drag: \(names()) \(tabs.selected)")
    check(bar.items.map(\.frame.minX) == bar.items.map(\.frame.minX).sorted() && bar.items.map { $0.toolTip! }.map { ($0 as NSString).lastPathComponent } == names(), "bar matches the tabs")

    // Files that move or go away
    let renamed = file("Work/Tools.md")
    try fm.moveItem(at: file("Projects"), to: file("Work"))
    main.sidebar(moved: file("Projects"), to: file("Work"))
    check(tabs.tabs[2].file == renamed && tabs.tabs[0].file == file("Work/Garden/Beds.md"), "renaming a folder updates every tab")
    try fm.removeItem(at: renamed)
    tabs.diskChanged()
    check(names() == ["Beds.md", "Garden plan.md"] && tabs.current.file == plan, "a deleted file closes its tab: \(names())")
    main.sidebar(trashed: file("Work"))
    check(names() == ["Garden plan.md"], "trashing a folder closes its tabs")

    // Closing
    main.newTab(nil)
    check(names() == ["Garden plan.md", "-"] && tabs.selected == 1 && window.title == "Notes", "empty tab")
    check(open(twin) && names() == ["Garden plan.md", "Tools.md"], "fills the empty tab")
    type("!")
    weak let closed = tabs.current
    autoreleasepool { main.closeTab(nil) }
    check(names() == ["Garden plan.md"] && disk(twin) == "twin!", "closing saves")
    wait(2) { closed == nil }
    check(closed == nil, "a closed tab is freed")
    main.closeTab(nil)
    check(names() == ["-"], "closing the last tab leaves it empty")

    // Many tabs
    for n in 1...14 { try Data("\(n)".utf8).write(to: file("Many \(n).md")); _ = open(file("Many \(n).md")) }
    spin()
    let shown = bar.items[13].convert(bar.items[13].bounds, to: bar)
    check(tabs.tabs.count == 14 && bar.bounds.insetBy(dx: -1, dy: -1).contains(shown), "scrolls to the chosen tab: \(shown) in \(bar.bounds)")
    snap("10-many-tabs")
    main.use(notes)
    check(names() == ["-"], "a new folder starts afresh")
    try testReopening()
}

/// Quitting and launching again, as far as the window can tell.
func testReopening() throws {
    let tabs = main.tabs, suite = "ragstone-tests-\(getpid())"
    Session.defaults = UserDefaults(suiteName: suite)!
    defer { Session.defaults.removePersistentDomain(forName: suite) }
    func names() -> [String] { tabs.tabs.map { $0.file?.lastPathComponent ?? "-" } }
    let files = (1...5).map { notes.appendingPathComponent("Many \($0).md") }
    let secret = scratch.appendingPathComponent("Secret.md")
    try Data("secret".utf8).write(to: secret)
    for f in files { _ = main.sidebar(open: f) }
    tabs.move(4, to: 0)
    tabs.select(2)
    check(tabs.current.file == files[1], "chosen file")
    let saved = Session.defaults.dictionary(forKey: "openTabs")!

    func relaunch() {
        main.use(notes) // Closes every tab, and records that.
        Session.defaults.set(saved, forKey: "openTabs")
        main.use(notes, restoringTabs: true)
    }
    relaunch()
    check(names() == ["Many 5.md", "Many 1.md", "Many 2.md", "Many 3.md", "Many 4.md"] && tabs.selected == 2, "tabs come back in order: \(names())")
    check(main.editor.textView.string == "2" && window.title == "Many 2", "the chosen file is shown")
    check(tabs.tabs.filter { $0.editor.note != nil }.count == 1, "other files are not read yet")
    tabs.select(4)
    check(main.editor.textView.string == "4", "a waiting tab is read when chosen")

    try fm.removeItem(at: files[0])
    try fm.removeItem(at: files[1])
    relaunch()
    check(names() == ["Many 5.md", "Many 3.md", "Many 4.md"] && tabs.selected == 0, "missing files are left out: \(names())")
    try fm.removeItem(at: files[2])
    tabs.diskChanged()
    check(names() == ["Many 5.md", "Many 4.md"], "a waiting tab closes if its file goes: \(names())")

    var altered = saved
    altered["files"] = ["../Secret.md", secret.path, "Many 4.md"]
    Session.defaults.set(altered, forKey: "openTabs")
    main.use(notes, restoringTabs: true)
    check(names() == ["Many 4.md"], "nothing outside the folder is opened: \(names())")
    altered["folder"] = "/elsewhere"
    Session.defaults.set(altered, forKey: "openTabs")
    main.use(notes, restoringTabs: true)
    check(names() == ["-"], "another folder's tabs are not used")
}

extension NSView {
    func firstDescendant<T: NSView>(_ type: T.Type) -> T? {
        for v in subviews { if let hit = v as? T ?? v.firstDescendant(type) { return hit } }
        return nil
    }
}
