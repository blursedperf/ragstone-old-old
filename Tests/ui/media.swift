import AVKit
import PDFKit

// Embeds, PDF markup and players, in the same window as main.swift.
func wait(_ seconds: Double, until ok: () -> Bool) {
    let end = Date().addingTimeInterval(seconds)
    while !ok(), Date() < end { spin(0.05) }
}

func testMedia() throws {
    var content = main.content
    let embeds = editor.embeds
    let files = scratch.appendingPathComponent("Media")
    try fm.createDirectory(at: files.appendingPathComponent("Files"), withIntermediateDirectories: true)
    let pdf = files.appendingPathComponent("Files/Plan.pdf")
    Samples.pdf(pdf)
    try Samples.wav(files.appendingPathComponent("Files/Tone.wav"))
    try Samples.video(files.appendingPathComponent("Files/Clip.mp4"))
    let text = "# Media\n![[Plan.pdf]]\nText after the PDF\n\n![Tone](Files/Tone.wav)\n![[Files/Clip.mp4]]\n![[Gone.pdf]]\nEnd\n![[Tone.wav]]"
    let note = files.appendingPathComponent("Note.md")
    try Data(text.utf8).write(to: note)
    window.setContentSize(NSSize(width: 1080, height: 1300))
    main.use(files)
    check(main.open( note), "opens the note")
    spin(0.3)
    func rect(_ needle: String) -> NSRect {
        let g = layout.glyphIndexForCharacter(at: (view.string as NSString).range(of: needle).location)
        return layout.lineFragmentUsedRect(forGlyphAt: g, effectiveRange: nil).offsetBy(dx: view.textContainerOrigin.x, dy: view.textContainerOrigin.y)
    }
    // A busy Mac takes longer to lay the note out and put each view in its place.
    wait(5) { embeds.views.count == 5 && !embeds.views.contains { v in ["Text after", "![Tone", "End"].contains { v.frame.intersects(rect($0)) } } }
    check(embeds.views.count == 5, "one view for each embed: \(embeds.views.count)")
    check(embeds.views.filter { $0 is AVPlayerView }.count == 3, "three players")
    for v in embeds.views {
        for needle in ["Media", "![[Plan", "Text after", "![Tone", "![[Files", "![[Gone", "End", "![[Tone"] {
            check(!v.frame.intersects(rect(needle)), "a view covers the line \(needle): \(v.frame) \(rect(needle))")
        }
        check(v.frame.maxY <= view.frame.height, "a view at the end is not cut off: \(v.frame.maxY) of \(view.frame.height)")
    }
    let players = embeds.views.compactMap { $0 as? AVPlayerView }
    wait(5) { players.allSatisfy { $0.player?.currentItem?.status == .readyToPlay } }
    check(players.allSatisfy { $0.player?.currentItem?.status == .readyToPlay }, "audio and video are ready to play")
    check(players.allSatisfy { $0.player?.allowsExternalPlayback == false && !$0.allowsPictureInPicturePlayback && !$0.updatesNowPlayingInfoCenter }, "no AirPlay")
    snap("5-embeds")

    // Editing elsewhere keeps the same views, moved to fit.
    let same = Set(embeds.views.map(ObjectIdentifier.init))
    window.makeFirstResponder(view)
    view.setSelectedRange(NSRange(location: 7, length: 0))
    view.insertText("\nA new line", replacementRange: view.selectedRange())
    spin(0.2)
    check(Set(embeds.views.map(ObjectIdentifier.init)) == same, "views survive typing")
    check(embeds.views.allSatisfy { !$0.frame.intersects(rect("Text after")) }, "views move with the text")

    // Embedding: a file already here is linked, one from elsewhere is copied in.
    let other = scratch.appendingPathComponent("Other [1].pdf")
    Samples.pdf(other, pages: 1)
    editor.embed([pdf, other], at: 7)
    wait(3) { view.string.contains("Other") }
    check(view.string.contains("\n![[Files/Plan.pdf]]\n![](Attachments/Other%20%5B1%5D.pdf)\n"), "embed inserts links: \(view.string.prefix(120))")
    check(fm.fileExists(atPath: files.appendingPathComponent("Attachments/Other [1].pdf").path) && fm.fileExists(atPath: other.path), "copied into Attachments")
    check(content.save(), "saves")

    // Markup
    embeds.onOpen(pdf)
    check(main.tabs.tabs.count == 2 && main.tabs.tabs[0] === content && content.file == note, "the note stays open in its own tab")
    let noteTab = content
    content = main.content
    let pane = content.pdf, pv = pane.pdfView
    check(content !== noteTab && content.file == pdf && window.title == "Plan.pdf", "opens full size")
    spin(0.3)
    let page = pv.document!.page(at: 0)!
    let markup = { page.annotations.filter { MarkupPDFView.markupTypes.contains($0.type ?? "") }.compactMap(\.type).sorted() }
    for tool in [MarkupTool.highlight, .underline, .strikeOut] {
        pv.setCurrentSelection(pv.document!.findString("hello", withOptions: []).first!, animate: false)
        pane.choose(tool)
        spin()
    }
    check(markup() == ["Highlight", "StrikeOut", "Underline"], "text markup: \(markup())")
    pane.choose(.draw)
    func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: pv.convert(pv.convert(NSPoint(x: x, y: y), from: page), to: nil), modifierFlags: [], timestamp: 0,
                           windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }
    pv.mouseDown(with: mouse(.leftMouseDown, 100, 420))
    for i in 1...20 { pv.mouseDragged(with: mouse(.leftMouseDragged, 100 + CGFloat(i) * 5, 420 + CGFloat(i % 5) * 3)) }
    pv.mouseUp(with: mouse(.leftMouseUp, 200, 420))
    spin()
    check(markup().contains("Ink"), "drawing")
    if let ink = page.annotations.first(where: { $0.type == "Ink" }) {
        check(abs(ink.bounds.minX - 97) < 2 && abs(ink.bounds.maxX - 203) < 2, "ink is where it was drawn: \(ink.bounds)")
    }
    pane.choose(.erase)
    pv.mouseDown(with: mouse(.leftMouseDown, 150, 425))
    spin()
    check(!markup().contains("Ink"), "erase")
    check(pane.undoManager !== view.undoManager, "separate undo")
    window.makeFirstResponder(pv)
    check(window.firstResponder !== window, "the PDF takes the keyboard")
    window.firstResponder!.tryToPerform(Selector(("undo:")), with: nil)
    spin()
    check(markup().contains("Ink"), "undo the erase")
    window.firstResponder!.tryToPerform(Selector(("redo:")), with: nil)
    check(!markup().contains("Ink"), "redo the erase")
    window.firstResponder!.tryToPerform(Selector(("undo:")), with: nil)
    snap("6-markup")
    // The open tab runs into the bar, in a theme whose bars are another colour than its page.
    let themes = ThemeStore.shared
    ThemeStore.shared = ThemeStore(defaults: Session.defaults, bundled: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/Themes"), imported: scratch.appendingPathComponent("Themes"))
    ThemeStore.shared.choose("Reedlight Day", dark: false)
    window.appearance = NSAppearance(named: .aqua)
    snap("6-markup-day")
    let strip = pane.view.subviews.compactMap { $0 as? PDFMarkupBar }.first!, barPicture = strip.bitmapImageRepForCachingDisplay(in: strip.bounds)!
    strip.cacheDisplay(in: strip.bounds, to: barPicture)
    let drawn = barPicture.colorAt(x: 3, y: 10)!.usingColorSpace(.sRGB)!, wanted = Theme.current.light![.background]!.usingColorSpace(.sRGB)!
    check(abs(drawn.redComponent - wanted.redComponent) + abs(drawn.greenComponent - wanted.greenComponent) + abs(drawn.blueComponent - wanted.blueComponent) < 0.03, "the PDF bar is the colour of the open tab: \(drawn) \(wanted)")
    window.appearance = nil
    ThemeStore.shared = themes
    NotificationCenter.default.post(name: ThemeStore.changed, object: nil)
    check(pane.save() && !pane.isDirty, "saves the PDF")
    let saved = PDFDocument(url: pdf)!
    let kinds = saved.page(at: 0)!.annotations.compactMap(\.type).sorted()
    check(kinds.filter { $0 != "Popup" } == ["Highlight", "Ink", "StrikeOut", "Underline"], "markup is in the file: \(kinds)")
    check(saved.pageCount == 2 && saved.string?.contains("hello garden") == true, "text is kept")
    // PDFKit draws in the background, so the window picture has blank pages. Draw the saved page instead.
    let picture = saved.page(at: 0)!.thumbnail(of: NSSize(width: 800, height: 1000), for: .mediaBox)
    let bitmap = NSBitmapImageRep(data: picture.tiffRepresentation!)!
    try bitmap.representation(using: .png, properties: [:])!.write(to: scratch.appendingPathComponent("8-saved-page.png"))
    let raw = String(decoding: try Data(contentsOf: pdf), as: UTF8.self)
    check(!raw.contains(NSFullUserName()) && !raw.contains(NSUserName()), "no user name in the file")
    check(saved.page(at: 0)!.annotations.allSatisfy { ($0.userName ?? "").isEmpty }, "no author on markup")
    Samples.pdf(pdf, pages: 3)
    wait(3) { pv.document?.pageCount == 3 }
    check(pv.document?.pageCount == 3, "picks up a changed PDF")

    // A password-protected file can be read but not changed.
    let locked = files.appendingPathComponent("Locked.pdf")
    PDFDocument(url: pdf)!.write(to: locked, withOptions: [.ownerPasswordOption: "o", .userPasswordOption: "u"])
    check(main.open( locked) && !main.content.pdf.pdfView.canMarkUp, "protected PDF is view only")
    content = main.content
    try Data("not a pdf".utf8).write(to: files.appendingPathComponent("Bad.pdf"))
    do { try content.open(files.appendingPathComponent("Bad.pdf")); check(false, "damaged PDF") } catch { check(content.file == locked, "a failed open keeps the current file") }

    // Playing in a tab
    check(main.open(files.appendingPathComponent("Files/Clip.mp4")), "opens a video")
    content = main.content
    let player = content.media.playerView!.player!
    wait(5) { player.currentItem?.status == .readyToPlay }
    player.isMuted = true
    player.play()
    wait(5) { player.currentTime().seconds > 0.2 }
    check(player.currentTime().seconds > 0.2, "video plays")
    snap("7-video")

    // A file that says it is a video but is really a playlist must not make a connection.
    let server = socket(AF_INET, SOCK_STREAM, 0)
    var a = sockaddr_in()
    a.sin_family = sa_family_t(AF_INET)
    a.sin_addr.s_addr = inet_addr("127.0.0.1")
    var size = socklen_t(MemoryLayout<sockaddr_in>.size)
    withUnsafeMutablePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = bind(server, $0, size); listen(server, 5); getsockname(server, $0, &size) } }
    _ = fcntl(server, F_SETFL, O_NONBLOCK)
    let evil = files.appendingPathComponent("Evil.mp4")
    try Data("#EXTM3U\n#EXT-X-TARGETDURATION:5\n#EXTINF:5,\nhttp://127.0.0.1:\(UInt16(bigEndian: a.sin_port))/x.ts\n#EXT-X-ENDLIST\n".utf8).write(to: evil)
    try content.open(evil)
    content.media.playerView!.player!.play()
    spin(2)
    check(accept(server, nil, nil) == -1 && errno == EWOULDBLOCK, "a disguised playlist makes no connection")
    close(server)
    content.close()
    window.setContentSize(NSSize(width: 1080, height: 720))
}
