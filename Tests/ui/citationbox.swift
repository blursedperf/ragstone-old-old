import AppKit

/// Problems with citations: found, underlined, explained and put right.
func testCitationBox() throws {
    let text = """
    ---
    aglc: true
    ---
    # Native title

    The Court rejected *terra nullius*.[^1] The Act followed.[^2] It has been amended since [^3].

    [^1]: *Mabo v Queensland [No 2]* (1992) 175 CLR 1 at 42.
    [^2]: Native Title Act 1993 (Cth) s 223.
    [^3]: Jane Smith & Ali Khan, ‘The Title’ (2004) 28(1) *Melbourne University Law Review* 1.
    """
    let essay = notes.appendingPathComponent("Essay.md"), plain = notes.appendingPathComponent("Plain.md")
    try Data(text.utf8).write(to: essay)
    try Data(text.replacingOccurrences(of: "aglc: true", with: "about: law").utf8).write(to: plain)
    main.use(notes)
    _ = main.open(essay)
    let cites = editor.cites, button = main.layout.bottom.cites
    wait(5) { cites.note != nil }
    func rules() -> [String] { cites.note?.issues.map(\.rule) ?? [] }
    check(rules() == ["ref-space", "ref-after-punct", "at-pinpoint", "leg-italics", "author-and"], "found: \(rules())")
    func line(_ words: String) -> Any? { layout.temporaryAttribute(.underlineColor, atCharacterIndex: (view.string as NSString).range(of: words).location, effectiveRange: nil) }
    check(line("Native Title Act") as? NSColor == .systemRed && line("Mabo") == nil, "underlined")
    check(!button.isHidden && button.title == "AGLC4: 3 errors, 2 warnings", "counted: \(button.title)")
    snap("200-underlined")

    // The box
    cites.show(cites.note!.issues.first { $0.rule == "at-pinpoint" }!)
    guard let panel = cites.box.panel, let box = panel.contentView?.subviews.first as? CiteBoxView else { return check(false, "a box") }
    check(box.buttons.map(\.title) == ["Change to “,”", "Ignore This Rule"] && box.spoken.contains("“at” is not used"), "says what: \(box.buttons.map(\.title)) \(box.spoken)")
    shot(panel, "201-box")
    box.buttons[0].performClick(nil)
    check(view.string.contains("175 CLR 1, 42.") && cites.box.panel == nil, "put right")
    wait(5) { cites.note != nil && !rules().contains("at-pinpoint") }
    view.undoManager?.undo()
    check(view.string == text, "undone")
    wait(5) { rules().contains("at-pinpoint") }
    cites.box.open(at: (view.string as NSString).range(of: "[^2]").location + 1)
    let number = cites.box.panel?.contentView?.subviews.first as? CiteBoxView
    check(number?.spoken.hasPrefix("Footnote 2. Native Title Act") == true && number?.buttons.first?.title == "Edit Footnote", "a footnote's number: \(number?.spoken ?? "")")
    if let panel = cites.box.panel { shot(panel, "202-number") }
    number?.buttons.first?.performClick(nil)
    let below = editor.strip.editor.textView
    check(editor.strip.isOpen && (below.string as NSString).substring(to: below.selectedRange().location).hasSuffix("s 223."), "goes to it")
    editor.strip.leave()

    // All at once
    let fixed = cites.fixAll()
    wait(5) { cites.note != nil && rules().isEmpty }
    check(fixed == 5 && rules().isEmpty && view.string.contains("since.[^3]") && view.string.contains("*Native Title Act 1993* (Cth)") && view.string.contains("Smith and Ali"), "\(fixed): \(rules()) \(view.string)")
    check(button.title == "AGLC4: no problems", button.title)
    view.undoManager?.undo()
    check(view.string == text, "in one step")
    wait(5) { rules().count == 5 }
    cites.ignore("author-and")
    wait(5) { cites.note != nil && rules().count == 4 }
    check(!rules().contains("author-and"), "ignored")
    CiteSettings.current = CiteSettings()

    // Being typed
    view.setSelectedRange(NSRange(location: view.string.utf16.count, length: 0))
    view.insertText("\n[^4]: *Wik Peoples v Queensland* (1996) 187", replacementRange: view.selectedRange())
    wait(5) { cites.note?.footnotes.definitions.count == 4 }
    check(!rules().contains("closing-stop") && !rules().contains("incomplete"), "not yet: \(rules())")
    check(cites.note != nil && line("Native Title Act") != nil, "the rest stays underlined")

    // Which notes. Each tab has its own editor.
    _ = main.open(plain)
    spin(0.4)
    check(main.editor.cites.note == nil, "not in other notes")
    check(!main.editor.cites.isOn && button.isHidden, "nor counted")
    main.toggleCitations(nil)
    wait(5) { main.editor.cites.note != nil }
    check(main.editor.textView.string.contains("aglc: true") && !button.isHidden, "turned on for it")
    main.toggleCitations(nil)
    spin(0.4)
    check(main.editor.textView.string.contains("aglc: false") && main.editor.cites.note == nil && button.isHidden, "and off")
    CiteSettings.current.scope = .all
    spin(0.3)
    check(!main.editor.cites.isOn, "unticked, it is left out of all notes")
    _ = main.open(plan)
    spin(0.3)
    check(main.editor.cites.isOn, "and others are in")
    // Closing a pane while its note is checked
    _ = main.open(essay)
    main.panes.split(.right)
    spin(0.3)
    _ = main.open(essay)
    wait(5) { main.editor.cites.note != nil }
    check(main.panes.panes.count == 2 && main.editor.cites.isOn, "in a second pane")
    main.closePane(nil)
    _ = main.open(essay)
    wait(5) { main.editor.cites.note != nil }
    check(main.panes.panes.count == 1 && main.editor.cites.note != nil && !button.isHidden, "and in the one that is left")
    ThemeStore.shared.mode = .dark
    _ = main.open(essay)
    wait(5) { main.editor.cites.note != nil }
    snap("203-dark")

    // The list, and the settings
    main.listCitations(nil)
    check(OpenMenu.current?.list.items.last?.title == "Fix All That Can Be Fixed", "listed: \(OpenMenu.current?.list.items.map(\.title) ?? [])")
    if let list = OpenMenu.current?.list { shot(list.window!, "204-list") }
    OpenMenu.current?.close()
    CiteSettings.current.off = ["author-and"]
    let settings = SettingsWindowController()
    settings.view.choose(4)
    shot(settings.window!, "205-settings")
}
