import AppKit

/// Switching between Coffers, each with its own tabs and recent notes.
func testCoffers() throws {
    let law = scratch.appendingPathComponent("Law"), other = scratch.appendingPathComponent("Other/Law")
    for folder in [law, other] { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
    try Data("# Torts\n".utf8).write(to: law.appendingPathComponent("Torts.md"))
    func link(_ url: URL) throws -> Coffer { Coffer(name: url.lastPathComponent, place: FolderAccess.place(of: url), link: .bookmark(try url.bookmarkData(options: .withSecurityScope))) }
    for folder in [other, law, notes] { Coffers.opened(try link(folder)) }
    main.use(notes)
    wait(4) { main.indexer!.index.notes.count == 3 }
    let button = main.layout.top.coffer, place = FolderAccess.place(of: law), home = FolderAccess.place(of: notes)
    _ = main.open(plan)
    _ = main.open(notes.appendingPathComponent("Projects/Tools.md"))
    let type = main.editor.textView
    window.makeFirstResponder(type)
    type.insertText("kept ", replacementRange: NSRange(location: 0, length: 0))

    // The menu under its name
    check(button.name == "Notes", "says which is open")
    button.performClick(nil)
    let titles = OpenMenu.current?.list.items.map(\.title) ?? []
    check(titles.first == "Coffers" && titles[1] == "Notes" && titles[2].hasPrefix("Law — ") && titles[3].hasPrefix("Law — ") && titles[2] != titles[3], "tells apart two with the same name: \(titles)")
    check(titles.contains("New Coffer…") && titles.contains("Open Folder as Coffer…") && OpenMenu.current?.list.items[1].state == .on, "and makes more")
    snap("190-coffers")
    OpenMenu.current?.close()

    // The Drawbridge
    main.switchCoffer(nil)
    func rows() -> [DrawbridgeResult] { main.drawbridge.rows.compactMap { if case .result(let r) = $0 { r } else { nil } } }
    check(rows().map(\.title) == ["Notes", "Law", "Law", "New Coffer…", "Open a Folder as a Coffer…"], "listed: \(rows().map(\.title))")
    snap("191-switch")
    main.drawbridge.close()

    // There and back
    main.openCoffer(at: place)
    spin()
    check(disk(notes.appendingPathComponent("Projects/Tools.md")).hasPrefix("kept "), "what was typed is saved first")
    check(button.name == "Law" && main.content.item == nil && Coffers.all.first?.place == place, "switched")
    _ = main.open(law.appendingPathComponent("Torts.md"))
    main.openCoffer(at: home)
    spin()
    check(main.tabs.tabs.map { $0.file?.lastPathComponent } == ["Garden plan.md", "Tools.md"] && main.tabs.selected == 1, "its tabs come back: \(main.tabs.tabs.map { $0.file?.lastPathComponent ?? "-" })")
    check(main.usage.recent(.note).first == "Projects/Tools.md", "and its recent notes: \(main.usage.recent(.note))")
    main.openCoffer(at: place)
    spin()
    check(main.tabs.tabs.map { $0.file?.lastPathComponent } == ["Torts.md"], "the other's too")

    // Taken off the list
    main.drawbridge.onForget(home)
    check(!Coffers.all.contains { $0.place == home } && fm.fileExists(atPath: plan.path), "forgotten, and its folder left alone")
    main.use(notes, restoringTabs: true)
    check(main.content.item == nil && main.usage.recent(.note).isEmpty, "with what was open in it")

    let words = { Coffers.words($0, home: "/Users/a", phone: "/var/x/Documents") }, cloud = "/Users/a/Library/Mobile Documents/"
    check(words(cloud + "com~apple~CloudDocs/Law") == "iCloud Drive/Law" && words(cloud + "iCloud~io~github~blursedperf~ragstone/Documents/Law") == "iCloud Drive/Ragstone/Law", "iCloud Drive")
    check(words("/Users/a/Notes") == "~/Notes" && words("/Users/ab/Notes") == "/Users/ab/Notes" && words("/var/x/Documents/Law") == "On My iPhone/Ragstone/Law", "home and phone")
    for place in ["iCloud Drive/Law", "iCloud Drive/Ragstone/Law", "~/Notes", "/Volumes/A/Notes"] { check(FolderAccess.place(of: URL(fileURLWithPath: FolderAccess.path(of: place))) == place, "there and back: \(place)") }
}
