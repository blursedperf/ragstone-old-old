import AppKit

// Drives the real window off screen, on a folder of sample notes, and saves pictures of it.
// The second argument picks a part, such as "notes" or "tabs", so that all can run at once.
let part = CommandLine.arguments[2]
let scratch = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("ui-" + part)
let fm = FileManager.default
try? fm.removeItem(at: scratch)
let notes = scratch.appendingPathComponent("Notes")
try fm.createDirectory(at: notes.appendingPathComponent("Projects/Garden"), withIntermediateDirectories: true)
let sample = """
# Garden plan
A paragraph with **bold**, *italic*, ***both***, `code`, ~~struck~~, ==marked== and a [link](https://example.com).

## Jobs
- Prune the roses, which is a long item that should wrap onto a second line and stay lined up with the text above it
  - Nested item
    - Deeper
- [ ] Buy compost
- [x] Sharpen shears
1. First
2. Second

> A quote with *emphasis*
> over two lines

```swift
let beds = 4   // **not bold**
```

| Bed | Crop |
|-----|------|
| 1   | Kale |

---
See [[Tools|the tool list]]. ![A photo](photo.png)
"""
let plan = notes.appendingPathComponent("Garden plan.md")
try Data(sample.utf8).write(to: plan)
try Data("# Tools\n".utf8).write(to: notes.appendingPathComponent("Projects/Tools.md"))
try Data("x".utf8).write(to: notes.appendingPathComponent("Projects/Garden/Beds.md"))

// Settings of its own, empty at the start, so that no run or part can affect another.
UserDefaults.standard.removePersistentDomain(forName: "ragstone-ui-" + part)
Session.defaults = UserDefaults(suiteName: "ragstone-ui-" + part)!

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let main = MainWindowController()
// Not the size that some other run left it.
_ = main.window!.setFrameAutosaveName("")
main.window!.setContentSize(NSSize(width: 1080, height: 720))
let window = main.window!, editor = main.editor, view = editor.textView
let storage = view.textStorage!, layout = view.layoutManager!
/// Lets the app run for a while, and until what it has put off to its next turn is done, however busy the computer is.
func spin(_ s: Double = 0.05) {
    RunLoop.main.run(until: Date().addingTimeInterval(s))
    for _ in 0..<3 {
        var isDone = false
        DispatchQueue.main.async { isDone = true }
        let end = Date() + 10
        while !isDone, Date() < end { RunLoop.main.run(mode: .default, before: Date() + 0.01) }
    }
}
func snap(_ name: String) {
    spin()
    let content = window.contentView!.superview!
    content.layoutSubtreeIfNeeded()
    let rep = content.bitmapImageRepForCachingDisplay(in: content.bounds)!
    content.cacheDisplay(in: content.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: scratch.appendingPathComponent(name + ".png"))
}
/// What is on screen for a line, from the glyphs themselves.
func shown(_ needle: String) -> String {
    let ns = view.string as NSString
    let r = ns.lineRange(for: ns.range(of: needle))
    layout.ensureLayout(for: view.textContainer!)
    var out = ""
    for g in 0..<layout.numberOfGlyphs {
        let c = layout.characterIndexForGlyph(at: g)
        guard NSLocationInRange(c, r), !layout.propertyForGlyph(at: g).contains(.null),
              storage.attribute(.mdCollapsed, at: c, effectiveRange: nil) == nil else { continue }
        let sub = storage.attribute(.mdSubstitute, at: c, effectiveRange: nil) as? String
        out += sub ?? ns.substring(with: NSRange(location: c, length: 1))
    }
    return out.trimmingCharacters(in: .newlines)
}
func caret(_ needle: String) { view.setSelectedRange(NSRange(location: (view.string as NSString).range(of: needle).location, length: 0)) }
func disk(_ url: URL) -> String { (try? String(contentsOf: url, encoding: .utf8)) ?? "<missing>" }

if part == "media" {
    try testMedia()
    finish("ui media")
}

let parts = ["tabs": testTabs, "tabkeys": testTabKeys, "coffers": testCoffers, "links": testLinks, "renames": testRenames, "themes": testThemes, "shortcuts": testShortcuts, "drawbridge": testDrawbridge, "slabs": testSlabs, "propertyslab": testPropertySlab, "tasks": testTasks, "daily": testDaily, "planner": testPlanner, "month": testMonth, "tables": testTables, "marks": testMarks, "slash": testSlash, "properties": testPropertiesBox, "templates": testTemplates, "pointer": testPointer, "looseleaf": testLoosePages, "database": testDatabaseTable, "board": testBoard, "bases": testNoteBases, "site": testSitePictures, "citations": testCitationBox, "footnotes": testFootnotes, "window": testWindow, "menus": testMenus, "dialogs": testDialogs, "panes": testPanes]
if let test = parts[part] {
    try test()
    finish("ui " + part)
}

snap("1-start")
main.use(notes)
check(main.open(plan) && main.editor.note?.lastPathComponent == "Garden plan.md", "opens")
snap("2-rendered")
// Everything at the top level starts at the left edge.
func left(_ needle: String) -> CGFloat {
    layout.ensureLayout(for: view.textContainer!)
    let g = layout.glyphIndexForCharacter(at: (view.string as NSString).range(of: needle).location)
    return layout.location(forGlyphAt: g).x
}
check(left(" ] Buy") == left("- Prune"), "check box lines up with bullets: \(left(" ] Buy"))")
check(left("Garden plan") == left("A paragraph"), "heading lines up with text")
check(shown("Garden plan") == "Garden plan", "heading: \(shown("Garden plan"))")
check(shown("bold").hasPrefix("A paragraph with bold, italic, both, code, struck, marked and a link."), shown("bold"))
check(shown("Prune").hasPrefix("• Prune"), shown("Prune"))
check(shown("Buy") == "☐ Buy compost", shown("Buy"))

window.makeFirstResponder(view)
caret("Garden plan")
spin()
check(shown("Garden plan") == "# Garden plan", "the caret shows a heading's marks")
caret("bold")
check(shown("Garden plan") == "Garden plan" && shown("bold").hasPrefix("A paragraph with **bold**, italic, both, code"), "and only those beside it: \(shown("bold"))")
snap("3-caret")
// A line that starts with punctuation keeps its place.
check(layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: (view.string as NSString).range(of: "- [ ] Buy").location), effectiveRange: nil).minY
      == layout.lineFragmentRect(forGlyphAt: layout.glyphIndexForCharacter(at: (view.string as NSString).range(of: "compost").location), effectiveRange: nil).minY, "hidden marks stay on their own line")

// Typing renders at once.
view.setSelectedRange(NSRange(location: view.string.utf16.count, length: 0))
view.insertText("\n## New **part**", replacementRange: view.selectedRange())
check(shown("New") == "New **part**", "marks show while beside the caret: \(shown("New"))")
view.insertNewline(nil)
check(shown("New") == "New part", "rendered after Return: \(shown("New"))")
// Opening a fence restyles what follows. Undo puts it back.
let before = view.string
spin() // closes the undo group
caret("## Jobs")
view.insertText("```\n", replacementRange: view.selectedRange())
check(shown("Prune").hasPrefix("- Prune"), "code below a new fence: \(shown("Prune"))")
spin()
view.undoManager!.undo()
spin()
check(view.string == before && shown("Prune").hasPrefix("• Prune"), "undo restores rendering")

// Lists
let tail = { view.setSelectedRange(NSRange(location: view.string.utf16.count, length: 0)) }
tail()
view.insertText("9. nine", replacementRange: view.selectedRange())
view.insertNewline(nil)
check(view.string.hasSuffix("9. nine\n10. "), "numbered list continues")
view.insertNewline(nil)
check(view.string.hasSuffix("9. nine\n"), "empty item ends the list")
view.insertText("- [x] t", replacementRange: view.selectedRange())
view.insertNewline(nil)
check(view.string.hasSuffix("- [x] t\n- [ ] "), "task continues unticked")

// Check box
caret("Garden plan")
let boxAt = (view.string as NSString).range(of: "[ ] Buy").location + 1
layout.ensureLayout(for: view.textContainer!)
let g = layout.glyphIndexForCharacter(at: boxAt)
let box = layout.boundingRect(forGlyphRange: NSRange(location: g, length: 1), in: view.textContainer!)
check(view.toggleCheckbox(at: NSPoint(x: box.midX + view.textContainerOrigin.x, y: box.midY + view.textContainerOrigin.y)), "check box hit")
check(view.string.contains("- [x] Buy"), "check box ticks")

// Bold on and off
view.setSelectedRange((view.string as NSString).range(of: "compost"))
view.toggleBold(nil)
check(view.string.contains("**compost**"), "bold on")
view.toggleBold(nil)
check(!view.string.contains("**compost**"), "bold off")

// Copying stays plain
view.setSelectedRange((view.string as NSString).range(of: "**bold**"))
check(view.validRequestor(forSendType: .string, returnType: nil) == nil, "nothing for Services")

// Saving, and changes from outside
spin(1.2)
check(!editor.isDirty && disk(plan) == view.string, "autosave")
try Data("# Changed outside\n".utf8).write(to: plan)
spin(1.5)
check(view.string == "# Changed outside\n", "picks up outside changes")
try Data().write(to: notes.appendingPathComponent("Another.md"))
spin(1.5)
wait(3) { main.indexer!.index.paths.contains("Another.md") }
check(main.indexer!.index.paths.contains("Another.md"), "a new file appears")

// New note, then rename
main.makeNote(.init())
check(main.editor.note?.lastPathComponent == "Untitled.md" && editor.note == plan, "new note opens in its own tab")
main.rename(main.editor.note!, to: "Seeds")
check(main.editor.note?.lastPathComponent == "Seeds.md" && fm.fileExists(atPath: notes.appendingPathComponent("Seeds.md").path), "rename follows: \(main.editor.note?.lastPathComponent ?? "-")")
window.makeFirstResponder(main.editor.textView)
main.editor.textView.insertText("- a\n", replacementRange: main.editor.textView.selectedRange())
check(main.editor.save() && disk(notes.appendingPathComponent("Seeds.md")) == "- a\n", "saves under the new name")
check(FileMove.path(URL(fileURLWithPath: "/a/bc/d"), movedFrom: URL(fileURLWithPath: "/a/b"), to: URL(fileURLWithPath: "/z")) == nil, "prefix is not a parent")

// Speed on a large note
let big = String(repeating: sample + "\n\n", count: 1_500)
let bigURL = notes.appendingPathComponent("Big.md")
try Data(big.utf8).write(to: bigURL)
let clock = ContinuousClock()
let openTime = try clock.measure { try editor.open(bigURL) }
window.makeFirstResponder(view)
view.setSelectedRange(NSRange(location: big.utf16.count / 2, length: 0))
// The best of a few runs, as other tests are busy at the same time.
let typeTime = (0..<5).map { _ in clock.measure { for _ in 0..<5 { view.insertText("a", replacementRange: view.selectedRange()) } } / 5 }.min()!
print("large note: \(big.utf8.count / 1024) KB, open \(openTime), each key \(typeTime)")
check(openTime < .seconds(4), "open time")
check(typeTime < .milliseconds(50), "typing time")
finish("ui notes")
