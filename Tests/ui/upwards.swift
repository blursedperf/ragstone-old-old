import AppKit

/// The arrows, from a page up to its tabs and the Drawbridge's button, and back.
func testTabKeys() throws {
    let codes = ["\u{F700}": 126, "\u{F701}": 125, "\u{F702}": 123, "\u{F703}": 124, "\r": 36, "\u{1B}": 53]
    let up = "\u{F700}", down = "\u{F701}", left = "\u{F702}", right = "\u{F703}"
    func press(_ key: String, _ held: NSEvent.ModifierFlags = [], isRepeat: Bool = false) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: held, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: isRepeat, keyCode: UInt16(codes[key] ?? 0))!
        window.firstResponder!.keyDown(with: event)
        spin(0.02)
    }
    main.use(notes)
    wait(4) { main.indexer!.index.notes.count == 3 }
    let button = main.layout.top.button
    var bar: TabBarView { main.tabs.bar }
    var text: EditorTextView { main.editor.textView }
    func isOnBar(_ n: Int) -> Bool { window.firstResponder === bar && bar.cursor == n }
    // A new tab
    let list = main.editor.placeholder.list
    main.content.focus()
    check(window.firstResponder === list && !list.isHidden && list.rows.map(\.title) == ["New Note", "New Database", "Today’s Note", "Planner", "Tasks", "Find a Note"], "a new tab offers: \(list.rows.map(\.title))")
    snap("179-new-tab")
    press(down); press(down); press(down); press("\r")
    check(main.content.planner != nil && main.tabs.tabs.count == 1, "Return opens the planner in this tab")
    main.tabs.newTab()
    main.content.focus()
    let tasks = main.editor.placeholder.list
    for _ in 0..<4 { press(down) }
    press("\r")
    check(main.drawbridge.isOpen && main.drawbridge.slab == .tasks, "Tasks")
    main.drawbridge.close()
    check(window.firstResponder === tasks, "and back to the list")
    main.use(notes)
    main.content.focus()
    press(up)
    check(isOnBar(0), "up from an empty tab: \(String(describing: window.firstResponder))")

    for path in ["Projects/Tools.md", "Projects/Garden/Beds.md", "Garden plan.md"] { _ = main.open(notes.appendingPathComponent(path)) }
    main.content.focus()
    // From a note
    text.setSelectedRange(NSRange(location: 4, length: 0))
    press(up)
    check(isOnBar(2) && bar.items[2].hasKeyboard, "up from the first line: \(String(describing: bar.cursor))")
    snap("180-tab")
    press(left)
    check(isOnBar(1) && main.tabs.selected == 2, "left goes along, and changes nothing yet")
    press("\r")
    check(isOnBar(1) && main.tabs.selected == 1 && window.title == "Beds", "Return shows it, and stays on the tabs: \(window.title)")
    press(left); press(down)
    check(main.tabs.selected == 0 && window.firstResponder === text && window.title == "Tools" && !bar.items[0].hasKeyboard, "down goes into the tab it is on: \(window.title)")
    press(up); press(left)
    check(isOnBar(3), "round the end, to the button that adds one")
    snap("181-add")
    press(right); press(right, .option)
    check(isOnBar(1) && main.tabs.tabs[1].file?.lastPathComponent == "Tools.md" && window.title == "Tools", "Option moves a tab: \(main.tabs.tabs.map { $0.file?.lastPathComponent ?? "-" })")
    press(left, .option)
    press("\u{1B}")
    check(window.firstResponder === text && main.tabs.selected == 0, "Escape goes back")

    // The Drawbridge
    press(up); press(up)
    check(window.firstResponder === button, "up from the tabs")
    snap("182-button")
    press(down)
    check(isOnBar(0), "and down again")
    press(up); press("\r")
    check(main.drawbridge.isOpen, "Return opens the Drawbridge")
    main.drawbridge.close()
    check(window.firstResponder === text, "closing it goes back to the note")
    press(up); press(up); press("\u{1B}")
    check(window.firstResponder === text, "Escape from the button")

    // What must stay in the note
    main.tabs.select(2)
    text.setSelectedRange(NSRange(location: (text.string as NSString).range(of: "Jobs").location, length: 0))
    let from = text.selectedRange().location
    press(up)
    check(window.firstResponder === text && text.selectedRange().location < from, "only from the first line")
    text.setSelectedRange(NSRange(location: 0, length: 0))
    /// Makes it the event the app is dealing with.
    func deal(isRepeat: Bool) -> NSEvent {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: up, charactersIgnoringModifiers: up, isARepeat: isRepeat, keyCode: 126)!
        NSApp.postEvent(event, atStart: true)
        return NSApp.nextEvent(matching: .keyDown, until: nil, inMode: .default, dequeue: true)!
    }
    text.keyDown(with: deal(isRepeat: true))
    check(window.firstResponder === text, "holding the key down stops at the top")
    _ = deal(isRepeat: false)
    text.setSelectedRange(NSRange(location: 0, length: 5))
    press(up, .shift)
    check(window.firstResponder === text, "so does selecting")

    // A box of properties, a table and an empty note at the top
    func open(_ name: String, _ body: String) throws {
        let file = notes.appendingPathComponent(name)
        try Data(body.utf8).write(to: file)
        main.filesChanged()
        _ = main.open(file)
        main.content.focus()
        spin()
    }
    try open("Boxed.md", "---\ncourt: HL\n---\nText\n")
    text.setSelectedRange(NSRange(location: 19, length: 0))
    press(up)
    check(text.properties!.view === window.firstResponder, "into the properties first: \(String(describing: window.firstResponder))")
    for _ in 0..<2 { press(up) }
    check(text.properties!.view === window.firstResponder, "to their heading")
    press(up)
    check(window.firstResponder === bar, "then the tabs")
    press(down)
    try open("Empty.md", "")
    press(up)
    check(window.firstResponder === bar, "from a note with nothing in it")
    press(down)
    try open("Short.md", "One line\n")
    text.setSelectedRange(NSRange(location: 9, length: 0))
    press(up)
    check(window.firstResponder === text, "the empty last line is not the first")
    press(up)
    check(window.firstResponder === bar, "but the one above is")
    press(down)

    // Other kinds of tab
    main.openPlanner(nil)
    spin()
    press(up)
    check(main.content.planner!.focused?.isDescendant(of: main.content.planner!.bar) == true, "the planner's own bar first")
    press(up)
    check(window.firstResponder === bar, "then the tabs, from the planner")
    press(down)
    check(window.firstResponder === main.content.planner!.view, "and back")
    main.makeDatabase("All")
    spin()
    for _ in 0..<12 where window.firstResponder !== bar { press(up) }
    check(window.firstResponder === bar, "from a database: \(String(describing: window.firstResponder))")
    press(down)
    let pdf = notes.appendingPathComponent("Plan.pdf")
    Samples.pdf(pdf)
    _ = main.open(pdf)
    main.content.focus()
    spin(0.3)
    press(up)
    check(window.firstResponder === bar, "from the top of a PDF: \(String(describing: window.firstResponder))")

    // Loose pages: their spines are the tabs.
    main.tabs.isLooseleaf = true
    main.tabs.select(0)
    press(up); press(right)
    check(isOnBar(1) && main.tabs.area.spines[1].hasKeyboard && !main.tabs.area.spines[0].hasKeyboard, "along the spines")
    snap("183-spine")
    press(down)
    check(main.tabs.selected == 1 && window.firstResponder === main.content.focusView && !main.tabs.area.spines[1].hasKeyboard, "into that page")
    main.tabs.isLooseleaf = false

    // An open sidebar is above the tabs.
    main.drawbridge.move(to: .left)
    main.drawbridge.open(over: window)
    main.content.focus()
    main.goToTabs(nil)
    press(up)
    check(main.drawbridge.hasKeyboard, "to the sidebar's search box")
    main.drawbridge.move(to: .top)
}
