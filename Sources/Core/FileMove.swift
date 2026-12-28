import Foundation

enum FileMove {
    /// Where `url` ends up when `old`, or a folder that holds it, becomes `new`.
    static func path(_ url: URL, movedFrom old: URL, to new: URL) -> URL? {
        if url.path == old.path { return new }
        guard url.path.hasPrefix(old.path + "/") else { return nil }
        return new.appendingPathComponent(String(url.path.dropFirst(old.path.count + 1)))
    }
}
