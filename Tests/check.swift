import Foundation
nonisolated(unsafe) var failures = 0
func check(_ ok: Bool, _ what: String, line: Int = #line) {
    if !ok { failures += 1; print("FAIL line \(line): \(what)"); fflush(stdout) } // Kept even if a later step crashes.
}
func finish(_ name: String) -> Never {
    print(failures == 0 ? "\(name): all passed" : "\(name): \(failures) failed")
    exit(failures == 0 ? 0 : 1)
}

/// Lets tests write links as they are in notes.
extension NoteLink: ExpressibleByStringLiteral {
    init(stringLiteral text: String) { self.init(text) }
}
