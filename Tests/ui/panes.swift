import AppKit
import PDFKit

func testPanes() throws {
    let panes = main.panes, box = panes.view
    func file(_ path: String) -> URL { notes.appendingPathComponent(path) }
    let tools = file("Projects/Tools.md"), beds = file("Projects/Garden/Beds.md")
    func names() -> [[String]] { panes.inOrder.map { $0.tabs.map { $0.file?.deletingPathExtension().lastPathComponent ?? "-" } } }
    func type(_ text: String, at place: Int? = nil) {
        let v = main.editor.textView
        window.makeFirstResponder(v)
        v.insertText(text, replacementRange: NSRange(location: place ?? v.string.utf16.count, length: 0))
        spin()
    }
    func undo(_ name: String = "undo:") { window.firstResponder!.tryToPerform(Selector((name)), with: nil); spin() }
    func texts() -> [String] { panes.allTabs.compactMap { $0.editor.note == tools ? $0.editor.textView.string : nil } }
    func command(_ id: String) {
        guard let command = CommandList.all.first(where: { $0.id == id }) else { return check(false, "no \(id)") }
        let item = NSMenuItem(title: "", action: command.action, keyEquivalent: "")
        item.tag = command.tag
        check(main.validateMenuItem(item), "\(id) is available")
        NSApp.sendAction(command.action, to: main, from: item)
        spin()
    }
    main.use(notes)
    _ = main.open(plan)
    _ = main.open(tools)

    // The same note twice
    main.content.focus()
    main.editor.textView.setSelectedRange(NSRange(location: 3, length: 0))
    command("app:split-right")
    check(names() == [["Garden plan", "Tools"], ["Tools"]] && panes.tree.ids.last == panes.active, "splitting shows the same note: \(names())")
    let left = panes.inOrder[0], right = panes.inOrder[1], a = left.current.editor, b = right.current.editor
    check(a !== b && a.document === b.document && window.firstResponder === b.textView && b.textView.selectedRange().location == 3, "one document, the keyboard, and the same place")
    check(left.view.frame.maxX + 1 == right.view.frame.minX && right.view.frame.maxX == box.bounds.maxX && abs(left.view.frame.width - right.view.frame.width) <= 1, "side by side")
    type("**one**\n")
    check(texts().allSatisfy { $0 == "# Tools\n**one**\n" }, "typing shows in both: \(texts())")
    a.textView.setSelectedRange(NSRange(location: 8, length: 0))
    type("Top\n", at: 0)
    check(a.textView.string == b.textView.string && a.textView.selectedRange().location == 12, "the other caret stays by its text: \(a.textView.selectedRange())")
    panes.go(.left)
    check(panes.current === left && window.firstResponder === a.textView, "goes left")
    type("two")
    check(b.textView.string == "Top\n# Tools\n**one**\ntwo" && b.textView.string == a.textView.string, "and back the other way")
    snap("26-same-note")
    panes.go(.right)
    undo()
    check(texts().allSatisfy { $0 == "Top\n# Tools\n**one**\n" }, "undo in one pane takes back what was typed in the other: \(texts())")
    undo()
    undo()
    check(texts().allSatisfy { $0 == "# Tools\n" }, "and carries on back through both: \(texts())")
    undo("redo:")
    check(texts().allSatisfy { $0 == "# Tools\n**one**\n" }, "redo")
    let bold = b.textView.textStorage!, mark = (bold.string as NSString).range(of: "one").location
    check((bold.attribute(.font, at: mark, effectiveRange: nil) as? NSFont)?.fontDescriptor.symbolicTraits.contains(.bold) == true
          && (a.textView.textStorage!.attribute(.font, at: mark, effectiveRange: nil) as? NSFont)?.fontDescriptor.symbolicTraits.contains(.bold) == true, "both are styled")
    // Every kind of change, at random, in either.
    var seed: UInt64 = 7
    func random(_ n: Int) -> Int { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int(seed >> 33) % max(n, 1) }
    let start = a.textView.string
    var same = true
    for _ in 0..<150 {
        let editor = random(2) == 0 ? a : b, v = editor.textView, length = v.string.utf16.count
        window.makeFirstResponder(v)
        switch random(5) {
        case 0: v.document_undo(editor)
        case 1: v.replace(NSRange(location: random(length), length: 0), with: ["x", "é\n", "- [ ] t\n", "```\n"][random(4)])
        case 2: let from = random(length); v.replace((v.string as NSString).rangeOfComposedCharacterSequences(for: NSRange(location: from, length: min(3, length - from))), with: "")
        case 3: v.setSelectedRange(NSRange(location: random(length + 1), length: 0)); v.insertNewline(nil)
        default: v.insertText("word ", replacementRange: NSRange(location: random(length + 1), length: 0))
        }
        spin(0.001)
        same = same && a.textView.string == b.textView.string
    }
    check(same, "always the same text")
    while a.document!.undo.canUndo { a.document!.undo.undo() }
    spin()
    check(a.textView.string == b.textView.string && "# Tools\n" == a.textView.string, "undo goes all the way back: \(a.textView.string.debugDescription) from \(start.debugDescription)")
    window.makeFirstResponder(b.textView)
    check(panes.current === right, "back at the right")
    type("kept")
    check(panes.saveAll() && disk(tools) == "# Tools\nkept" && !a.isDirty && !b.isDirty, "saved once")
    try Data("# Outside\n".utf8).write(to: tools)
    panes.diskChanged()
    check(texts().allSatisfy { $0 == "# Outside\n" }, "a change from outside shows in both")
    type("more ")
    main.closeTab(nil)
    check(names() == [["Garden plan", "Tools"]] && panes.active == panes.tree.ids[0] && window.firstResponder === a.textView, "closing a pane's last tab closes it: \(names())")
    check(a.textView.string == "# Outside\nmore " && !a.document!.undo.canUndo, "the other keeps the text")
    type("again")
    undo()
    check(a.textView.string == "# Outside\nmore ", "and can still undo")

    // Opening goes to the pane that has the file
    command("app:split-down")
    check(panes.inOrder[0].view.frame.maxY + 1 == panes.inOrder[1].view.frame.minY, "one above the other")
    _ = main.open(beds)
    check(names() == [["Garden plan", "Tools"], ["Tools", "Beds"]], "opens in the pane in use: \(names())")
    _ = main.open(plan)
    check(names() == [["Garden plan", "Tools"], ["Tools", "Beds"]] && main.content.file == plan && panes.current === panes.inOrder[0], "goes to the tab that has the file")
    check(window.title == "Garden plan", "the title follows")

    // Using a pane
    window.makeFirstResponder(panes.inOrder[1].current.editor.textView)
    check(panes.current === panes.inOrder[1] && window.title == "Beds", "the keyboard chooses the pane")
    check(!panes.inOrder[0].bar.isInUse && panes.inOrder[1].bar.isInUse, "the others step back")
    main.newTab(nil)
    main.content.focus()
    panes.pressed(at: NSPoint(x: 100, y: 100))
    spin()
    check(panes.current === panes.inOrder[0] && window.firstResponder === main.editor.textView, "so does a click")
    panes.pressed(at: NSPoint(x: 100, y: box.bounds.maxY - 50))
    spin()
    check(main.content.file == nil && window.firstResponder === main.editor.placeholder.list, "a click in an empty pane takes the keyboard from the other")
    main.closeTab(nil)

    // Moving tabs and panes
    command("app:move-tab-right")
    check(names() == [["Garden plan", "Tools"], ["Tools"], ["Beds"]] && main.content.file == beds, "to a new pane: \(names())")
    command("app:swap-pane-left")
    check(names() == [["Garden plan", "Tools"], ["Beds"], ["Tools"]] && main.content.file == beds, "swap: \(names())")
    snap("27-three-panes")
    command("app:move-tab-up")
    check(names() == [["Garden plan", "Tools", "Beds"], ["Tools"]], "to the pane above, and an empty one goes: \(names())")
    let wide = panes.inOrder[0].view.frame.height
    command("app:pane-taller")
    check(panes.inOrder[0].view.frame.height > wide, "taller")
    command("app:equalise-panes")
    check(abs(panes.inOrder[0].view.frame.height - panes.inOrder[1].view.frame.height) <= 1, "equal")
    command("app:rotate-split")
    check(panes.inOrder[1].view.frame.minY == 0, "rotate")
    command("app:zoom-pane")
    check(panes.inOrder[0].view.frame == box.bounds && panes.inOrder[1].view.isHidden && panes.dividers.isEmpty, "zoom")
    command("app:next-pane")
    check(panes.isZoomed && !panes.inOrder[1].view.isHidden && panes.inOrder[0].view.isHidden, "zoom follows the pane in use")
    command("app:zoom-pane")
    check(!panes.isZoomed && !panes.inOrder[0].view.isHidden, "and back")

    // Dividers
    let divider = panes.dividers[0]
    func mouse(_ kind: NSEvent.EventType, _ point: NSPoint, in view: NSView) -> NSEvent {
        NSEvent.mouseEvent(with: kind, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    check(box.hitTest(box.convert(NSPoint(x: divider.frame.midX + 2, y: 300), to: box.superview)) === divider, "easy to catch")
    divider.mouseDown(with: mouse(.leftMouseDown, NSPoint(x: divider.frame.midX, y: 300), in: box))
    divider.mouseDragged(with: mouse(.leftMouseDragged, NSPoint(x: 300, y: 300), in: box))
    divider.mouseUp(with: mouse(.leftMouseUp, NSPoint(x: 300, y: 300), in: box))
    check(abs(panes.inOrder[0].view.frame.width - 300) <= 1, "drag a divider: \(panes.inOrder[0].view.frame)")
    let arrow = String(UnicodeScalar(NSRightArrowFunctionKey)!)
    divider.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: arrow, charactersIgnoringModifiers: arrow, isARepeat: false, keyCode: 124)!)
    check(panes.inOrder[0].view.frame.width > 310, "and with an arrow")
    panes.equalise()

    // Dragging tabs
    let first = panes.tree.ids[0], second = panes.tree.ids[1]
    func drag(_ pane: TabsController, _ index: Int, to point: NSPoint, look: String? = nil) {
        let item = pane.bar.items[index]
        item.mouseDown(with: mouse(.leftMouseDown, NSPoint(x: 40, y: 10), in: item))
        item.mouseDragged(with: mouse(.leftMouseDragged, NSPoint(x: pane.view.frame.minX + 60, y: 20), in: box))
        item.mouseDragged(with: mouse(.leftMouseDragged, point, in: box))
        if let look { check(panes.dropMark.superview === box, "shows where it will go"); snap(look) }
        item.mouseUp(with: mouse(.leftMouseUp, point, in: box))
        spin()
        check(panes.dropMark.superview == nil, "the mark goes")
    }
    let w = box.bounds.width, h = box.bounds.height
    check(panes.drop(from: first, at: NSPoint(x: w * 0.75, y: h / 2)) == .pane(second, nil) && panes.drop(from: first, at: NSPoint(x: w * 0.6, y: h / 2)) == .pane(second, .left), "into a pane, or beside it")
    check(panes.drop(from: first, at: NSPoint(x: w - 5, y: h / 2)) == .window(.right) && panes.drop(from: first, at: NSPoint(x: w * 0.7, y: 80)) == .window(.up), "along the window")
    check(panes.drop(from: first, at: NSPoint(x: w / 4, y: h / 2)) == nil && panes.drop(from: second, at: NSPoint(x: w * 0.75, y: h * 0.7)) == nil, "nowhere")
    drag(panes.inOrder[0], 2, to: NSPoint(x: w * 0.5 + 10, y: 15), look: "28-drop-tab")
    check(names() == [["Garden plan", "Tools"], ["Beds", "Tools"]] && main.content.file == beds, "between another pane's tabs: \(names())")
    drag(panes.inOrder[1], 0, to: NSPoint(x: w * 0.25, y: h * 0.9), look: "29-drop-pane")
    check(names() == [["Garden plan", "Tools"], ["Beds"], ["Tools"]] && panes.tree.neighbour(of: panes.active, .up) == first, "below a pane: \(names())")
    drag(panes.inOrder[2], 0, to: NSPoint(x: w * 0.25, y: h * 0.25))
    check(names() == [["Garden plan", "Tools"], ["Beds"]] && main.content.file == tools, "a file is once in a pane: \(names())")
    drag(panes.inOrder[1], 0, to: NSPoint(x: 5, y: h * 0.25))
    check(names() == [["Beds"], ["Garden plan", "Tools"]], "along the window's side: \(names())")
    drag(panes.inOrder[1], 0, to: NSPoint(x: w * 0.75, y: h * 0.5))
    check(names() == [["Beds"], ["Garden plan", "Tools"]], "let go where it was, nothing moves: \(names())")

    // Files that move or go
    try fm.moveItem(at: tools, to: file("Projects/Kit.md"))
    panes.go(.left)
    _ = main.open(file("Projects/Kit.md"))
    main.panes.diskChanged()
    check(names() == [["Beds", "Kit"], ["Garden plan"]], "a file that has gone closes: \(names())")
    command("app:split-right")
    try fm.moveItem(at: file("Projects"), to: file("Work"))
    main.moved(file("Projects"), to: file("Work"))
    check(panes.allTabs.filter { $0.file == file("Work/Kit.md") }.count == 2 && panes.allTabs.contains { $0.file == file("Work/Garden/Beds.md") }, "a renamed folder")
    try fm.removeItem(at: file("Work/Kit.md"))
    main.panes.diskChanged()
    check(names() == [["Beds"], ["Garden plan"]], "both copies close, and the empty pane: \(names())")

    // Reopening
    panes.go(.right)
    main.closeTab(nil)
    check(names() == [["Beds"]], "closed")
    main.reopenClosedTab(nil)
    check(names() == [["Beds", "Garden plan"]], "reopened: \(names())")
    command("app:split-right")
    command("app:split-down")
    _ = main.open(beds)
    panes.go(.up)
    let tree = panes.tree, was = names(), saved = Session.defaults.dictionary(forKey: "openTabs")!
    main.use(notes)
    check(names() == [["-"]] && panes.dividers.isEmpty, "a new folder starts afresh: \(names())")
    Session.defaults.set(saved, forKey: "openTabs")
    main.use(notes, restoringTabs: true)
    spin()
    check(panes.tree == tree && names() == was && panes.current === panes.inOrder[1] && main.content.file == plan, "panes come back at launch: \(names())")
    check(panes.allTabs.filter { $0.file == plan && $0.editor.document != nil }.allSatisfy { $0.editor.document === main.editor.document }, "and share what they had")
    command("app:merge-panes")
    check(names() == [["Garden plan", "Beds"]] && main.content.file == plan, "merge: \(names())")
    command("app:split-right")
    command("app:close-other-panes")
    check(names() == [["Garden plan"]], "close others: \(names())")
    var damaged = saved
    damaged["layout"] = Data("{\"tree\":{}}".utf8)
    Session.defaults.set(damaged, forKey: "openTabs")
    main.use(notes, restoringTabs: true)
    check(names() == [["-"]], "damaged settings start afresh")

    // Shortcuts whose keys type something else with Shift
    let menu = MainMenu(ShortcutStore(UserDefaults(suiteName: "ragstone-ui-panes-keys")!))
    for (id, code) in [("app:split-down", 42), ("app:equalise-panes", 24), ("app:zoom-pane", 36), ("app:focus-pane-left", 123)] as [(String, CGKeyCode)] {
        let item = menu.bar.items.flatMap { $0.submenu!.items }.first { $0.identifier?.rawValue == id }!
        let target = MenuProbe()
        (item.target, item.action) = (target, #selector(MenuProbe.chosen))
        item.menu!.autoenablesItems = false
        // Made by the system, as a keyboard's are, but never sent to it.
        let press = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true)!
        press.flags = code == 123 ? [.maskCommand, .maskAlternate, .maskNumericPad, .maskSecondaryFn] : [.maskCommand, .maskShift]
        NSApp.mainMenu = menu.bar
        check(menu.bar.performKeyEquivalent(with: NSEvent(cgEvent: press)!) && target.count == 1, "\(id) answers its keys")
    }

    // Typing in a long note that shows twice
    let big = file("Big.md")
    try Data(String(repeating: sample + "\n\n", count: 700).utf8).write(to: big)
    _ = main.open(big)
    command("app:split-right")
    let long = main.editor.textView
    long.setSelectedRange(NSRange(location: 2_000, length: 0))
    let time = ContinuousClock().measure { for _ in 0..<10 { long.insertText("a", replacementRange: long.selectedRange()) } } / 10
    print("panes: typing in \(long.string.utf16.count / 1000)k characters shown twice takes \(time) a key")
    check(time < .milliseconds(80), "typing keeps up: \(time)")
    check(main.editor.document!.editors.allSatisfy { $0.textView.string == long.string }, "in both")
    _ = panes.saveAll()
    main.closeTab(nil)

    // A PDF in two panes
    let pdf = file("Two.pdf"), data = NSMutableData()
    var page = CGRect(x: 0, y: 0, width: 300, height: 300)
    let context = CGContext(consumer: CGDataConsumer(data: data)!, mediaBox: &page, nil)!
    for _ in 0..<3 { context.beginPDFPage(nil); context.endPDFPage() }
    context.closePDF()
    try (data as Data).write(to: pdf)
    _ = main.open(pdf)
    main.content.pdf.pageNumber = 1
    command("app:split-right")
    let p = panes.inOrder[0].current.pdf, q = panes.inOrder[1].current.pdf
    check(p !== q && p.file === q.file && p.pdfView.document === q.pdfView.document, "a PDF is shared too")
    let ink = MarkupPDFView.ink([NSPoint(x: 20, y: 20), NSPoint(x: 90, y: 90)], .red)!
    q.pdfView.onAdd([(ink, q.pdfView.document!.page(at: 0)!)])
    check(p.isDirty && q.isDirty && p.pdfView.document!.page(at: 0)!.annotations.count == 1, "markup shows in both")
    p.undo(nil)
    check(p.pdfView.document!.page(at: 0)!.annotations.isEmpty, "undone from the other pane")
    p.redo(nil)
    main.closeTab(nil)
    check(p.pdfView.document != nil && p.save() && PDFDocument(url: pdf)!.page(at: 0)!.annotations.count == 1, "closing one leaves the other whole")
}

final class MenuProbe: NSObject {
    var count = 0
    @objc func chosen() { count += 1 }
}

private extension EditorTextView {
    /// Undo or redo, as the menus would.
    func document_undo(_ editor: EditorController) {
        guard let undo = editor.document?.undo else { return }
        if undo.canUndo { undo.undo() } else if undo.canRedo { undo.redo() }
    }
}
