import UIKit

/// Coffers on the phone. A folder on the phone stands in for the one in iCloud Drive, which a simulator has none of.
@MainActor func testCoffers(_ home: Home) async {
    home.dismiss(animated: false)
    await pause()
    let cloud = FileManager.default.temporaryDirectory.appendingPathComponent("Cloud", isDirectory: true)
    try? FileManager.default.removeItem(at: cloud)
    try? FileManager.default.createDirectory(at: cloud, withIntermediateDirectories: true)
    CofferPlaces.cloud = cloud
    let first = home.place
    home.show(file("Tasks.md"))
    let tabs = home.tabs

    home.start(inCloud: true)
    await until("starts in iCloud Drive") { home.place == "iCloud Drive/Ragstone/Notes" }
    check(FileManager.default.fileExists(atPath: cloud.appendingPathComponent("Notes/Welcome.md").path), "with a note to begin from")
    await shoot("40-coffer-empty")
    home.start(inCloud: true)
    await pause()
    check((try? FileManager.default.contentsOfDirectory(atPath: cloud.path)) == ["Notes"], "never a second one")

    // Made on another device
    try? FileManager.default.createDirectory(at: cloud.appendingPathComponent("Law"), withIntermediateDirectories: true)
    var menu: [UIMenuElement] = []
    home.cofferMenu { menu = $0 }
    await until("menu") { !menu.isEmpty }
    let listed = (menu.first as? UIMenu)?.children.compactMap { $0 as? UIAction } ?? []
    check(listed.map(\.title) == ["Notes", "Law"] && listed.map(\.state) == [.on, .off] && listed.last?.subtitle == "iCloud Drive/Ragstone", "lists them: \(listed.map(\.title))")

    home.switchCoffer()
    await until("list") { home.drawbridge?.titles.contains("Law") == true }
    await shoot("41-switch-coffer")
    home.drawbridge?.perform(.openCoffer("iCloud Drive/Ragstone/Law"))
    await until("switched") { home.place == "iCloud Drive/Ragstone/Law" }
    check(home.tabs.isEmpty, "nothing open in a new one")
    home.perform(.create("Torts"))
    await until("made") { home.tabs.count == 1 }

    home.use(notes, at: first)
    await until("back") { home.place == first }
    check(home.tabs == tabs && home.shown == tabs.last, "its tabs come back")
    home.openCoffer(at: "iCloud Drive/Ragstone/Law")
    await until("and again") { home.place == "iCloud Drive/Ragstone/Law" }
    check(home.tabs.map(\.lastPathComponent) == ["Torts.md"], "the other's too")
    await shoot("42-coffer-name")
}

/// The caret is no taller than its letters, and stands on their line.
@MainActor func testCaret(_ note: NotePage) {
    let view = note.text
    for words in ["duty** is", "Duty of care", "One point"] {
        let place = (view.text as NSString).range(of: words)
        guard place.location != NSNotFound, let from = view.position(from: view.beginningOfDocument, offset: place.location + 2) else { check(false, "has \(words)"); continue }
        let box = view.caretRect(for: from), font = view.textStorage.attribute(.font, at: place.location + 2, effectiveRange: nil) as! UIFont
        let glyph = view.layoutManager.glyphIndexForCharacter(at: place.location + 2), line = view.layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let base = line.minY + view.layoutManager.location(forGlyphAt: glyph).y + view.textContainerInset.top
        check(box.height <= font.lineHeight + 0.5 && abs(box.minY + font.ascender - base) < 1, "caret at “\(words)”: \(box), base \(base), letters \(font.lineHeight)")
    }
}
