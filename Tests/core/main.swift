import Foundation

func kinds(_ s: String) -> [LineKind] { BlockParser.parse(Array(s.utf16)).map(\.shape.kind) }
func shape(_ s: String) -> LineShape { BlockParser.parse(Array(s.utf16))[0].shape }
/// The text that has a given style, joined with "|".
func styled(_ s: String, _ style: InlineStyle) -> String {
    let u = Array(s.utf16), st = InlineParser.styles(for: u)
    var parts: [String] = [], run: [UInt16] = []
    for i in u.indices {
        if st[i].contains(style) { run.append(u[i]) } else if !run.isEmpty { parts.append(String(decoding: run, as: UTF16.self)); run = [] }
    }
    if !run.isEmpty { parts.append(String(decoding: run, as: UTF16.self)) }
    return parts.joined(separator: "|")
}
func visible(_ s: String) -> String {
    let u = Array(s.utf16), st = InlineParser.styles(for: u)
    return String(decoding: u.indices.filter { !st[$0].contains(.syntax) }.map { u[$0] }, as: UTF16.self)
}

// Blocks
check(kinds("") == [.blank], "empty")
check(kinds("# A\n") == [.heading(1), .blank], "heading")
check(kinds("#tag") == [.paragraph], "a tag is not a heading")
check(kinds("####### x") == [.paragraph], "seven hashes")
check(kinds("- a\n* b\n+ c\n1. d\n12) e") == [.bullet, .bullet, .bullet, .ordered, .ordered], "lists")
check(kinds("- [ ] a\n- [x] b\n- [y] c") == [.task(.open), .task(.done), .bullet], "tasks")
check(kinds("- [/] a\n1. [-] b\n2) [X] c\n1. [ ]\n[ ] d") == [.task(.inProgress), .task(.cancelled), .task(.done), .ordered, .paragraph], "marks and numbered tasks")
check(shape("  12. [ ] a").bodyStart == 10, "the length of a numbered box")
check(kinds("a\n---\n* * *") == [.paragraph, .rule, .rule], "rules")
check(kinds("```swift\n# no\n```\n# yes") == [.fence, .code, .fence, .heading(1)], "fence")
check(kinds("````\n```\n````") == [.fence, .code, .fence], "longer fence")
check(kinds("> ```\n> a\nb") == [.fence, .code, .paragraph], "a fence ends with its quote")
check(kinds("---\na: 1\n---\nb") == [.frontMatter, .frontMatter, .frontMatter, .paragraph], "front matter")
check(kinds("---\na") == [.rule, .paragraph], "unclosed front matter")
check(kinds("|a|b|\n|-|-|\n|1|2|\nx") == [.tableRow, .tableDelimiter, .tableRow, .paragraph], "table")
check(kinds("a | b\n- | -\n1 | 2") == [.tableRow, .tableDelimiter, .tableRow], "table without outer pipes")
check(kinds("a\r\n# b\r\n") == [.paragraph, .heading(1), .blank], "CRLF")
let q = shape("> > ## Hi")
check(q.quoteDepth == 2 && q.quoteLength == 4 && q.kind == .heading(2) && q.bodyStart == 7, "nested quote")
check(shape("  - a").indentColumns == 2 && shape("\t- a").indentColumns == 4, "indent")

// Inline
check(styled("a **b** c", .bold) == "b" && visible("a **b** c") == "a b c", "bold")
check(styled("*i* _j_", .italic) == "i|j", "italic")
check(visible("***x***") == "x" && styled("***x***", .bold) == "x" && styled("***x***", .italic) == "x", "both")
check(visible("**a *b* c**") == "a b c" && visible("*a **b** c*") == "a b c", "nested emphasis")
check(visible("**a *b***") == "a b", "shared close")
check(visible("snake_case_name 2 * 3 * 4") == "snake_case_name 2 * 3 * 4", "not emphasis")
check(styled("`a*b*`", .code) == "a*b*" && styled("`a*b*`", .italic).isEmpty, "code is literal")
check(visible("``a`b``") == "a`b", "double backticks")
check(visible("~~s~~ ==h== \\*x\\*") == "s h *x*", "strike, highlight, escape")
check(visible("[t](http://x.y/(z)) ![alt](p.png)") == "t alt", "link and image")
check(visible("[[Note]] [[Note|label]] [a][b]") == "Note label a", "wiki and reference links")
check(visible("[^1] [] [](x) [ab]") == "[^1] [] [](x) [ab]", "left alone")
check(styled("see https://a.b/c. ok", .link) == "https://a.b/c", "bare URL")
check(visible("<https://a.b>") == "https://a.b", "autolink")
check(visible("**é😀**") == "é😀", "outside the BMP")

// Random input must not crash, and line lengths must add up.
var rng = SystemRandomNumberGenerator()
let alphabet = Array("*_`[]()!<>#-~=|\\ \t\n\r>1.xh:😀".utf16)
for _ in 0..<20_000 {
    let u = (0..<Int.random(in: 0...60, using: &rng)).map { _ in alphabet.randomElement(using: &rng)! }
    let lines = BlockParser.parse(u)
    check(lines.reduce(0) { $0 + $1.shape.length } == u.count, "coverage")
    for l in lines { check(l.shape.bodyStart <= l.shape.contentLength || l.shape.kind == .blank, "bounds \(l)") }
    _ = InlineParser.styles(for: u)
}

// Hostile input must finish quickly.
let clock = ContinuousClock()
for pattern in ["*a ", "[", "`a``", "**a*", "[a](", "~~a", "![[", "\\", "> "] {
    let line = Array(String(repeating: pattern, count: 9_999 / pattern.count).utf16)
    let t = clock.measure { for _ in 0..<20 { _ = InlineParser.styles(for: line); _ = BlockParser.parse(line) } } / 20
    check(t < .milliseconds(60), "\(pattern) took \(t) per line")
}

// Diff
let a = BlockParser.parse(Array("a\nb\nc".utf16)), b = BlockParser.parse(Array("a\nbb\nc".utf16))
check(LineDiff.common(a, b) == (1, 1), "diff")
check(LineDiff.index(of: 2, in: a) == 1 && LineDiff.index(of: 5, in: a) == 2, "line index")

// Links
check(NoteLink("A/B#C d") == NoteLink(" A/B # C d ") && NoteLink("A").heading == nil && NoteLink("#H").name.isEmpty, "link parts")
check(InlineParser.parse(Array("a [[N|l]] `[[no]]` ![[e.pdf]] [[M#h]]".utf16)).links.filter { !$0.isEmbed }.map(\.note) == ["N", "M#h"], "links in a line")
func links(_ s: String) -> [NoteLink] { InlineParser.parse(Array(s.utf16)).links.map(\.note) }
check(links("[a](My%20Note.md) [b](<../My Note.md> \"T\") [c](x/N.md#The%20end) [d](#Here) [e](Case%20v1.2) [f](N)") == ["My Note", "../My Note", "x/N#The end", "#Here", "Case v1.2", "N"].map { (l: NoteLink) in
    var l = l; if !l.name.isEmpty, !["Case v1.2", "N"].contains(l.name) { l.name += ".md" }; return l }, "Markdown links to notes: \(links("[a](My%20Note.md) [b](<../My Note.md> \"T\")"))")
check(links("[a](https://x.y/N.md) [b](mailto:a@b.c) [c](www.x.com) [d](pic.png) [e](x/) [f]() [g][N] [](A.md) [z](N.md#) [h]( )").map(\.name) == ["N.md"], "nothing on the web, and no other files")
check(links("[a](A%231.md#b%20c)") == [NoteLink(name: "A#1.md", heading: "b c")], "a name with a hash")
check(links("[see [[Inner]] now](Outer.md)").map(\.name) == ["Inner", "Outer.md"], "links in the order of their names")
check(NoteLink.matches(heading: "the-end-2", "The End: 2") && NoteLink.matches(heading: "THE END", " The end ") && !NoteLink.matches(heading: "end", "The end"), "headings")
func openLink(_ s: String) -> Int? { NoteLink.openLink(in: Array(s.utf16)) }
check(openLink("see [[Gar") == 6 && openLink("[[") == 2, "a link being typed")
check(openLink("[[a]] b") == nil && openLink("[a") == nil && openLink("[[a|b") == nil && openLink("") == nil, "no link being typed")
check(NoteLink.matches("ga", in: ["Big garden", "Garden", "Notes/Gate", "Zoo"]) == ["Garden", "Notes/Gate", "Big garden"], "best matches first")

// Embeds
func embed(_ s: String) -> Embed? { Embed.parse(Array(s.utf16)[...]) }
check(embed("![[a b.pdf]]") == Embed(target: "a b.pdf", page: nil, kind: .pdf), "wiki embed")
check(embed("![[x/a.pdf#page=3|Label]]") == Embed(target: "x/a.pdf", page: 3, kind: .pdf), "page and label")
check(embed("![Clip](x/my%20clip.MP4) ") == Embed(target: "x/my clip.MP4", page: nil, kind: .video), "Markdown embed")
check(embed("![](a(1).mp3)")?.target == "a(1).mp3" && embed("![a](b.wav \"T\")")?.target == "b.wav", "brackets and title")
for no in ["[[a.pdf]]", "![[a.png]]", "![[a.md]]", "![](https://x.y/a.mp4)", "![[/etc/a.pdf]]", "![a](x.pdf) and ![b](y.pdf)", "![[a.pdf]] and ![[b.pdf]]", "![[]]", "![]()"] {
    check(embed(no) == nil, "not an embed: \(no)")
}
for path in ["Attachments/a b.pdf", "x/we[ird]|#1 (2).mp4", "é#page=2.pdf"] {
    check(embed(Embed.markdown(for: path))?.target == path || path.contains("#page="), "round trip \(Embed.markdown(for: path))")
}

try testRewriting()
testFacts()
testSearch()
testDrawbridgeParts()
testOutline()
testTasks()
testDaily()
testPlanner()
testTables()
testSlashMenu()
testProperties()
testTemplatesCore()
testLooseleaf()
testYaml()
testExpressions()
testDatabases()
testPropertyUse()
testDatabaseTests()
testBoards()
testNoteDatabases()
try testPropertyChanges()
testPaneTree()
check(WordCount("---\na: b\n---\nOne two’s – 3 - x\n") == .init(words: 4, characters: 17), "words: \(WordCount("---\na: b\n---\nOne two’s – 3 - x\n"))")
check(WordCount("") == .init(words: 0, characters: 0) && WordCount("naïve 東京").words == 2, "words in other scripts")
try testIndexer()
testShortcuts()

// Files
let fm = FileManager.default
let dir = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(UUID().uuidString)
try fm.createDirectory(at: dir.appendingPathComponent("Sub"), withIntermediateDirectories: true)
func throwsError(_ e: NoteError, _ body: () throws -> Void) -> Bool {
    do { try body(); return false } catch { return error as? NoteError == e }
}
let note = dir.appendingPathComponent("n10.md")
let bytes = Data([0xEF, 0xBB, 0xBF]) + Data("é\r\nx\n".utf8)
try bytes.write(to: note)
chmod(note.path, 0o600)
let back = try NoteIO.read(note)
check(Data(back.text.utf8) == bytes, "BOM and CRLF survive a round trip")
try NoteIO.write(Data("new".utf8), to: note)
var st = stat()
stat(note.path, &st)
check(st.st_mode & 0o777 == 0o600, "saving keeps permissions")
let link = dir.appendingPathComponent("link.md")
try fm.createSymbolicLink(atPath: link.path, withDestinationPath: "/etc/hosts")
check(throwsError(.notRegularFile) { _ = try NoteIO.read(link) }, "symbolic link refused")
let pipe = dir.appendingPathComponent("pipe.md")
mkfifo(pipe.path, 0o600)
check(throwsError(.notRegularFile) { _ = try NoteIO.read(pipe) }, "pipe refused")
let bad = dir.appendingPathComponent("bad.md")
try Data([0xFF, 0xFE, 0x41]).write(to: bad)
check(throwsError(.notText) { _ = try NoteIO.read(bad) }, "not UTF-8")
try Data(count: NoteIO.maxBytes + 1).write(to: bad)
check(throwsError(.tooLarge) { _ = try NoteIO.read(bad) }, "too large")
check(throwsError(.missing) { _ = try NoteIO.read(dir.appendingPathComponent("none.md")) }, "missing")
for name in ["", " ", ".x", "a/b", "../x", "a:b", "a\nb"] { check(throwsError(.badName) { _ = try NoteIO.validName(name) }, "name \(name)") }
for f in ["n2.md", ".hidden.md", "image.png"] { try Data().write(to: dir.appendingPathComponent(f)) }
let outside = dir.deletingLastPathComponent().appendingPathComponent("outside-\(UUID().uuidString).pdf")
try Data("x".utf8).write(to: outside)
let inner = dir.appendingPathComponent("Embeds")
try fm.createDirectory(at: inner.appendingPathComponent("Deep"), withIntermediateDirectories: true)
try Data("x".utf8).write(to: inner.appendingPathComponent("Deep/in.pdf"))
try fm.createSymbolicLink(at: inner.appendingPathComponent("link.pdf"), withDestinationURL: outside)
try fm.createSymbolicLink(at: inner.appendingPathComponent("up"), withDestinationURL: dir.deletingLastPathComponent())
let finder = FileFinder(root: inner)
let from = inner.appendingPathComponent("n.md")
check(finder.resolve("Deep/in.pdf", from: from)?.path == inner.path + "/Deep/in.pdf", "resolve by path")
check(finder.resolve("IN.pdf", from: from)?.path == inner.path + "/Deep/in.pdf", "resolve by name")
for bad in ["../" + outside.lastPathComponent, "link.pdf", "up/" + outside.lastPathComponent, "none.pdf"] {
    check(finder.resolve(bad, from: from) == nil, "stays inside: \(bad)")
}
check(finder.relativePath(outside) == nil && finder.relativePath(inner.appendingPathComponent("Deep/in.pdf")) == "Deep/in.pdf", "relative path")
try fm.removeItem(at: inner)
try fm.removeItem(at: outside)
let root = FileNode(url: dir, isFolder: true)
check(root.children.map(\.name) == ["Sub", "bad.md", "n2.md", "n10.md"] || root.children.map(\.name) == ["Sub", "bad.md", "n2.md", "n10.md", "pipe.md"], "tree \(root.children.map(\.name))")
try fm.removeItem(at: dir)
testLineTools()
try testSetAside()
testUndoSteps()
testCitations()
testNoteCitations()
testFootnoteOrder()
testFootnoteChaos()
finish("core")
