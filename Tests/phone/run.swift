import UIKit

// These run inside the app, in the simulator, and work it as a person would: through its own views.

let shots = ProcessInfo.processInfo.environment["OUT"] ?? NSTemporaryDirectory()
/// A notes folder made afresh for each run.
let notes = FileManager.default.temporaryDirectory.appendingPathComponent("Notes", isDirectory: true)
func file(_ path: String) -> URL { notes.appendingPathComponent(path) }
func onDisk(_ path: String) -> String { (try? String(contentsOf: file(path), encoding: .utf8)) ?? "(missing)" }

@MainActor func pause(_ seconds: Double = 0.3) async { try? await Task.sleep(for: .seconds(seconds)) }

/// Waits for something to come true, for up to five seconds.
@MainActor func until(_ what: String, line: Int = #line, _ isTrue: () -> Bool) async {
    for _ in 0..<100 { if isTrue() { return }; await pause(0.05) }
    check(false, "timed out: " + what, line: line)
}

/// A picture of the whole screen, with the keyboard.
@MainActor func shoot(_ name: String) async {
    await pause(0.5)
    let want = shots + "/\(name).want"
    FileManager.default.createFile(atPath: want, contents: nil)
    for _ in 0..<100 where FileManager.default.fileExists(atPath: want) { await pause(0.05) }
}

let essay = """
---
court: High Court
tags: [torts, duty]
---
# Duty of care

A **duty** is owed to a *neighbour*, says ==Lord Atkin==. See [[Donoghue]] and [[Not made yet]].

- [ ] Read the case 📅 \(Day.today().text)
- [x] Buy a folder
- One point
	- A point under it

1. First
2. Second

> [!tip] Remember
> The snail may not have been there.

## Breach

Use `code` here.

```
let snail = false
```

![[Outline.pdf#page=2]]

| Case | Year |
| --- | --- |
| Donoghue | 1932 |

"""

func makeNotes() throws {
    try? FileManager.default.removeItem(at: notes)
    for folder in ["Cases", "Torts/Week 1"] { try FileManager.default.createDirectory(at: file(folder), withIntermediateDirectories: true) }
    try essay.write(to: file("Torts/Duty.md"), atomically: true, encoding: .utf8)
    try "# Donoghue v Stevenson\n\nA snail in a bottle.\n\nBack to [[Duty#Breach]].\n".write(to: file("Cases/Donoghue.md"), atomically: true, encoding: .utf8)
    try "- [ ] Email the tutor\n- [ ] Return books ⏫\n".write(to: file("Tasks.md"), atomically: true, encoding: .utf8)
    try (1...120).map { "## Part \($0)\n\nSome words about part \($0).\n" }.joined(separator: "\n").write(to: file("Long.md"), atomically: true, encoding: .utf8)
    let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 300, height: 400)).pdfData { page in
        for n in 1...3 { page.beginPage(); ("Page \(n)" as NSString).draw(at: CGPoint(x: 40, y: 40), withAttributes: [.font: UIFont.systemFont(ofSize: 40)]) }
    }
    try pdf.write(to: file("Torts/Outline.pdf"))
}

@MainActor func runTests(_ window: UIWindow) {
    Task { @MainActor in
        do {
            for key in UserDefaults.standard.dictionaryRepresentation().keys { UserDefaults.standard.removeObject(forKey: key) }
            try makeNotes()
        } catch { check(false, "\(error)") }
        // The app starts as it does the first time.
        let home = Home()
        window.rootViewController = home
        await testStart(home)
        await testNote(home)
        await testProperties(home)
        await testDrawbridge(home)
        await testFiles(home)
        await testLooks(home)
        await testCoffers(home)
        finish("phone")
    }
}
