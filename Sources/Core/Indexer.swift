import Foundation

/// Keeps a NoteIndex up to date without holding up the app. Use it from the main thread.
final class Indexer {
    /// Text beyond this much in total is not kept for searching. Facts always are.
    private static let maxText = 256 * 1024 * 1024
    private let root: URL
    private let queue = DispatchQueue(label: "index", qos: .userInitiated)
    private var isRunning = false, isStale = false
    private(set) var index = NoteIndex()
    var onChange: () -> Void = {}

    init(root: URL) { self.root = root }

    /// Reads the notes that changed since the last time. Calls that come while it is
    /// working lead to one more pass, not many.
    func refresh() {
        guard !isRunning else { isStale = true; return }
        isRunning = true
        let old = index, root = root
        queue.async { [weak self] in
            let new = Self.update(old, root)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isRunning = false
                if let new { self.index = new; self.onChange() }
                if self.isStale { self.isStale = false; self.refresh() }
            }
        }
    }

    /// Nil if nothing has changed.
    static func update(_ old: NoteIndex, _ root: URL) -> NoteIndex? {
        let paths = FileFinder.paths(in: root)
        let notes = paths.filter { FileKind(ext: ($0 as NSString).pathExtension) == .note }
        let prints = notes.map { Fingerprint(root.appendingPathComponent($0, isDirectory: false)) }
        let changed = notes.indices.filter { i in
            guard let known = old.notes[notes[i]] else { return true }
            return known.fingerprint != prints[i]
        }
        if changed.isEmpty, paths == old.paths { return nil }

        var kept = old.notes
        if paths != old.paths { let now = Set(notes); kept = kept.filter { now.contains($0.key) } }
        for i in changed { kept[notes[i]] = nil }
        let used = kept.values.reduce(0) { $0 + ($1.text?.bytes.count ?? 0) }
        let budget = Budget(maxText - used)

        var read = [IndexedNote?](repeating: nil, count: changed.count)
        read.withUnsafeMutableBufferPointer { slots in
            let slots = UncheckedSlots(slots)
            DispatchQueue.concurrentPerform(iterations: changed.count) { n in
                autoreleasepool { slots.buffer[n] = Self.read(notes[changed[n]], root, prints[changed[n]], budget) }
            }
        }
        for note in read { if let note { kept[note.path] = note } }
        return NoteIndex(paths: paths, notes: kept, old: old)
    }

    /// A note that cannot be read is known by its name alone.
    private static func read(_ path: String, _ root: URL, _ fingerprint: Fingerprint?, _ budget: Budget) -> IndexedNote {
        // Reading a note that iCloud has moved off this Mac would make the system download it.
        guard let fingerprint, !fingerprint.isOffloaded,
              let (text, _) = try? NoteIO.read(root.appendingPathComponent(path, isDirectory: false)) else {
            return IndexedNote(path: path, facts: NoteFacts([]), text: nil, fingerprint: fingerprint)
        }
        let room = budget.take(text.utf8.count)
        return IndexedNote(path: path, facts: NoteFacts(Array(text.utf16)), text: room ? SearchText(text) : nil, fingerprint: fingerprint)
    }

    /// Each thread writes only its own slot.
    private struct UncheckedSlots: @unchecked Sendable {
        let buffer: UnsafeMutableBufferPointer<IndexedNote?>
        init(_ buffer: UnsafeMutableBufferPointer<IndexedNote?>) { self.buffer = buffer }
    }

    /// How much more text there is room for, shared between threads.
    private final class Budget: @unchecked Sendable {
        private let lock = NSLock()
        private var left: Int
        init(_ left: Int) { self.left = left }
        func take(_ size: Int) -> Bool {
            lock.withLock {
                guard size <= left else { return false }
                left -= size
                return true
            }
        }
    }
}
