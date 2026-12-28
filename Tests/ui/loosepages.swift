import AppKit

/// Looseleaf tabs: a pane's pages side by side.
func testLoosePages() throws {
    var files: [URL] = []
    for name in ["One", "Two", "Three", "Four", "Five"] {
        files.append(notes.appendingPathComponent(name + ".md"))
        try Data("# \(name)\n\nSome text in \(name.lowercased()), long enough to wrap onto another line of a page that is not very wide at all.\n".utf8).write(to: files.last!)
    }
    main.use(notes)
    for file in files { _ = main.open(file) }
    main.tabs.select(0)
    spin()
    let pane = main.tabs, area = pane.area
    func names() -> [String] { pane.tabs.map { $0.file!.deletingPathExtension().lastPathComponent } }
    func isWhole(_ n: Int) -> Bool {
        let left = area.spines[n].frame.minX, right = n + 1 < area.spines.count ? area.spines[n + 1].frame.minX : area.bounds.width
        return right - left >= area.places.page - 2
    }
    func mouse(_ type: NSEvent.EventType, _ point: NSPoint, _ from: NSView) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: from.convert(point, to: nil), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    func click(_ spine: SpineView, y: CGFloat = 200) {
        let point = NSPoint(x: spine.bounds.midX, y: y)
        spine.mouseDown(with: mouse(.leftMouseDown, point, spine))
        spine.mouseUp(with: mouse(.leftMouseUp, point, spine))
        spin()
    }
    func drag(_ spine: SpineView, to point: NSPoint, in other: NSView) {
        spine.mouseDown(with: mouse(.leftMouseDown, NSPoint(x: 16, y: 200), spine))
        spine.mouseDragged(with: mouse(.leftMouseDragged, point, other))
        spine.mouseUp(with: mouse(.leftMouseUp, point, other))
        spin()
    }

    // On
    main.toggleLooseleaf(nil)
    window.makeFirstResponder(pane.current.editor.textView)
    spin()
    check(area.spines.count == 5 && pane.tabs.allSatisfy { !$0.view.isHidden } && pane.bar.items.isEmpty, "side by side, with spines for tabs")
    check(isWhole(0) && area.spines[0].frame.minX == 0 && area.spines[4].frame.maxX <= area.bounds.width, "the chosen one is whole: \(area.spines.map(\.frame.minX))")
    snap("100-looseleaf")

    // Choosing
    click(area.spines[4])
    check(pane.selected == 4 && isWhole(4) && area.spines[0].frame.minX == 0 && area.spines[1].frame.minX == 32, "a click brings one forward: \(area.spines.map(\.frame.minX))")
    check(window.firstResponder === pane.current.editor.textView && main.editor.note == files[4], "with the keyboard")
    main.previousTab(nil)
    main.previousTab(nil)
    spin()
    check(pane.selected == 2 && isWhole(2), "so do the commands")
    snap("101-middle")
    let place = area.offset
    window.makeFirstResponder(pane.tabs[1].editor.textView)
    spin()
    check(pane.selected == 1 && isWhole(1) && area.offset < place, "and the keyboard going to its page")
    area.scroll(to: 99_999)
    check(area.offset == area.places.most && pane.selected == 1, "scrolls to the end, and no further")
    let text = pane.current.editor.textView
    text.insertText("x", replacementRange: NSRange(location: 0, length: 0))
    check(text.string.hasPrefix("x#") && pane.current.editor.save(), "typing goes in the page")

    // Moving and closing
    pane.select(0)
    spin()
    drag(area.spines[0], to: NSPoint(x: area.spines[1].frame.maxX - 3, y: 300), in: area)
    check(names() == ["Two", "One", "Three", "Four", "Five"] && pane.selected == 1, "a spine is dragged along: \(names())")
    click(area.spines[4])
    let before = area.offset
    click(area.spines[4], y: 14)
    check(names() == ["Two", "One", "Three", "Four"] && before > 0, "its × closes it: \(names())")
    main.panes.split(.right)
    spin()
    let other = main.tabs
    check(!other.isLooseleaf && pane.isLooseleaf, "a new pane has plain tabs")
    drag(area.spines[0], to: NSPoint(x: 200, y: 300), in: other.view)
    check(names() == ["One", "Three", "Four"] && other.tabs.contains { $0.file == files[1] } && area.spines.count == 3, "a page is dragged to another pane: \(names())")
    main.panes.go(.left)
    spin()
    check(area.spines.allSatisfy { $0.frame.minX >= 0 && $0.frame.maxX <= area.bounds.width + 0.5 }, "fits a narrow pane")
    snap("102-two-panes")

    // Kept, and with the strip
    let saved = main.panes.session
    check(saved.panes.values.filter(\.isLooseleaf).count == 1, "part of the session")
    saved.save(for: notes)
    main.use(notes, restoringTabs: true)
    spin()
    check(main.panes.inOrder[0].isLooseleaf && main.panes.inOrder[0].area.spines.count == 3 && !main.panes.inOrder[1].isLooseleaf, "comes back at launch")
    let back = main.panes.inOrder[0]
    Session.defaults.set(true, forKey: TabsController.stripKey)
    NotificationCenter.default.post(name: ThemeStore.changed, object: nil)
    spin()
    check(back.bar.items.count == 3 && back.area.spines.count == 3, "tabs above the pages too, if wanted")
    Session.defaults.set(false, forKey: TabsController.stripKey)
    ThemeStore.shared = ThemeStore(defaults: Session.defaults, bundled: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Themes"), imported: scratch.appendingPathComponent("Themes"))
    ThemeStore.shared.choose("Reedlight Night", dark: true)
    window.appearance = NSAppearance(named: .darkAqua)
    main.panes.zoom()
    spin()
    snap("103-dark")
    check(back.area.spines[back.selected].frame.minX + back.area.places.page <= back.area.bounds.width + 1, "the chosen page stays in view as the pane grows")
    back.isLooseleaf = false
    spin()
    check(back.area.spines.isEmpty && back.bar.items.count == 3 && back.tabs.filter { !$0.view.isHidden }.count == 1 && back.current.view.frame == back.area.bounds, "off again")

    // A PDF, which lies over the page before it
    let pdf = notes.appendingPathComponent("Plan.pdf")
    Samples.pdf(pdf)
    back.isLooseleaf = true
    back.select(1)
    _ = main.open(pdf)
    spin(0.3)
    check(back.current.pdf.url == pdf && back.selected == 2, "opening a file from a page stays on the file")
    check(back.tabs[1].view.frame.maxX > back.tabs[2].view.frame.minX, "over the one before")
    /// The colour on screen at a point in the PDF's page, from its top left.
    func shade(_ x: CGFloat, _ y: CGFloat) -> NSColor? {
        let content = window.contentView!.superview!, rep = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
        content.cacheDisplay(in: content.bounds, to: rep)
        let page = back.current.view, at = page.convert(NSPoint(x: x, y: page.isFlipped ? y : page.bounds.height - y), to: nil), scale = CGFloat(rep.pixelsWide) / content.bounds.width
        return rep.colorAt(x: Int(at.x * scale), y: Int((content.bounds.height - at.y) * scale))
    }
    // The page's colour, as in the note beside it.
    let beside = shade(-125, 300)
    check(beside != nil && shade(6, 6) == beside && shade(6, 20) == beside, "its toolbar hides what is under it: \(shade(6, 6) as Any), \(beside as Any)")
    snap("104-pdf")
    ThemeStore.shared.choose("Reedlight Day", dark: false)
    window.appearance = NSAppearance(named: .aqua)
    window.setContentSize(NSSize(width: 520, height: 600))
    spin(0.3)
    func parts(_ view: NSView) -> [NSView] { view.subviews.flatMap { [$0] + parts($0) } }
    let bar = parts(back.current.view).compactMap { $0 as? PDFMarkupBar }.first!
    check(bar.bounds.width <= back.current.view.bounds.width && bar.arrangedSubviews.allSatisfy { $0.isHidden || $0.superview == nil || $0.frame.maxX <= bar.bounds.width }, "and fits a narrow page")
    snap("105-pdf-narrow")
}
