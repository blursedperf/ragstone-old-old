import Foundation

/// Copies of what iCloud set aside.
func testSetAside() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ragstone-aside-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let note = folder.appendingPathComponent("Law.md"), date = Date(timeIntervalSince1970: 1_790_000_000), day = Day.today(date).text
    try Data("from the phone".utf8).write(to: note)
    func keep(_ text: String, _ device: String?) throws -> String? { try SetAside.keep(.init(data: Data(text.utf8), date: date, device: device), beside: note)?.lastPathComponent }
    let first = try keep("from the Mac", "My Mac/Pro")
    check(first != nil && first!.hasPrefix("Law (conflict \(day)") && first!.hasSuffix(").md") && !first!.contains("/"), "beside the note: \(first ?? "nil")")
    check(try String(contentsOf: folder.appendingPathComponent(first ?? ""), encoding: .utf8) == "from the Mac", "holds the other version")
    check(try keep("from the Mac", "iPhone") == nil, "not twice, when both devices bring it out")
    check(try keep("from the phone", nil) == nil, "not when it is the same as the note")
    let second = try keep("a third", nil)
    check(second != nil && second != first, "another version has its own copy")
    check(try String(contentsOf: note, encoding: .utf8) == "from the phone", "the note is left alone")
    check(SetAside.bringOut(["Law.md"], in: folder).isEmpty, "nothing to find outside iCloud")
}
