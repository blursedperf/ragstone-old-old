import Foundation

/// Renames `old` to `new` among `files`, and returns what `text` in `note` becomes.
/// `files` and `note` are as they were before.
private func after(_ old: String, _ new: String, _ files: [String], in note: String, _ text: String) -> String {
    let move = Move(old: old, new: new)
    let units = Array(text.utf16)
    let edits = LinkRewriter(move, paths: files.map(move.after)).edits(for: units, note: move.after(note)).edits
    return String(decoding: TextEdit.apply(edits, to: units), as: UTF16.self)
}

func testRewriting() throws {
    let files = ["Start.md", "Old.md", "Sub/Deep.md", "Sub/Other.md", "Files/Plan.pdf", "Files/my clip.mp4"]
    func start(_ old: String, _ new: String, _ text: String) -> String { after(old, new, files, in: "Start.md", text) }
    check(start("Old.md", "New.md", "é😀 [[Old]] [[old|x]] [[Old#H]] [[Old.md]] [[ Old ]]") == "é😀 [[New]] [[New|x]] [[New#H]] [[New.md]] [[ New ]]", "every form of link")
    check(start("Old.md", "New.md", "[[Other]] [[None]] [[#Old]] `[[Old]]` Old\n```\n[[Old]]\n```") == "[[Other]] [[None]] [[#Old]] `[[Old]]` Old\n```\n[[Old]]\n```", "leaves the rest alone")
    check(start("Old.md", "New.md", "# [[Old]]\n> - [ ] a **[[Old]]**\n| [[Old]] | b |") == "# [[New]]\n> - [ ] a **[[New]]**\n| [[New]] | b |", "inside other marks")
    check(start("Sub", "Dir", "[[Deep]] [[Sub/Deep]] [[Sub/Deep.md#x|y]]") == "[[Deep]] [[Dir/Deep]] [[Dir/Deep.md#x|y]]", "folder")
    check(start("Files/Plan.pdf", "Files/A b.pdf", "![[Plan.pdf#page=2]]\n![[Files/Plan.pdf|l]]\n![](Files/Plan.pdf)\n![x](<Files/Plan.pdf> \"T\")\n[[Plan.pdf]]")
        == "![[A b.pdf#page=2]]\n![[Files/A b.pdf|l]]\n![](Files/A%20b.pdf)\n![x](<Files/A%20b.pdf> \"T\")\n[[A b.pdf]]", "embeds")
    check(start("Files/my clip.mp4", "Files/c.mp4", "![](Files/my%20clip.mp4) ![](https://a.b/my%20clip.mp4)") == "![](Files/c.mp4) ![](https://a.b/my%20clip.mp4)", "encoded names, and never web addresses")
    check(start("Old.md", "A #1.md", "[x](Old.md) [y](old.md#h \"T\") [z](<Old.md>) [w](Old) [v](https://a.b/Old.md)") == "[x](A%20%231.md) [y](A%20%231.md#h \"T\") [z](<A%20%231.md>) [w](A%20%231) [v](https://a.b/Old.md)", "Markdown links: \(start("Old.md", "A #1.md", "[x](Old.md) [w](Old)"))")
    check(after("Old.md", "Sub/In/New.md", files, in: "Sub/Deep.md", "[a](../Old.md)") == "[a](In/New.md)" && after("Old.md", "Files/New.md", files, in: "Sub/Deep.md", "[a](../Old.md) [[../Old]]") == "[a](../Files/New.md) [[../Files/New]]", "keeps going up from the note's folder")
    // The note itself moves with its folder.
    check(after("Sub", "Dir", files, in: "Sub/Deep.md", "[[Other]] [[Sub/Other]] [[../Old]]") == "[[Other]] [[Dir/Other]] [[../Old]]", "a note inside the folder")
    // A new name can come between a link and the file it used to find.
    check(after("Old.md", "Deep.md", files, in: "Start.md", "[[Deep]] [[Old]]") == "[[Sub/Deep]] [[Deep]]", "a rename that hides another note")
    check(after("Sub/Deep.md", "Sub/Old.md", files, in: "Start.md", "[[Deep]]") == "[[Sub/Old]]", "a new name already in use")
    check(LinkRewriter(Move(old: "Old.md", new: "A#1.md"), paths: ["A#1.md", "S.md"]).edits(for: Array("[[Old]]".utf16), note: "S.md") == ([], 1), "a name links cannot hold")

    // FolderMap must agree with FileFinder about what is on disk.
    let fm = FileManager.default
    let root = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("map-\(UUID().uuidString)")
    let tree = ["A.md", "B.txt", "x/A.md", "x/C.md", "x/y/C.md", "x/y/D.md", "z/D.md", "z/e.pdf", "x/v1.2.md"]
    for path in tree {
        let url = root.appendingPathComponent(path)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data().write(to: url)
    }
    check(FileFinder.paths(in: root) == tree.sorted(), "lists the folder: \(FileFinder.paths(in: root))")
    let map = FolderMap(tree), finder = FileFinder(root: root)
    for note in tree {
        for name in ["A", "a.md", "B", "C", "D", "x/C", "y/C", "../A", "../../B", "../../../A", "e.pdf", "e", "v1.2", "z/D.md", "none", "./A"] {
            let real = finder.resolveLink(name, from: root.appendingPathComponent(note)).map { String($0.path.dropFirst(root.path.count + 1)) }
            check(map.resolveLink(name, from: note) == real, "[[\(name)]] in \(note): \(map.resolveLink(name, from: note) ?? "-") but \(real ?? "-")")
        }
    }
    try fm.removeItem(at: root)
}
