import Foundation

/// A note on disk. Reading and writing wait for iCloud, so they happen away from the screen, one at a time.
final class NoteFile {
    enum Outcome {
        case saved
        /// Something else changed the note as well. What was written here is in a copy beside it.
        case conflict(copy: URL, onDisk: String)
        case failed(Error)
    }

    /// Every file in the notes folder is changed on this queue.
    static let queue = DispatchQueue(label: "files", qos: .userInitiated)

    private var url: URL
    /// What the file held when it was last read or written here. Only the queue touches it.
    private var known = Data()

    init(_ url: URL) { self.url = url }

    /// Waits for iCloud to bring the file if it is not on this phone.
    func read(then done: @escaping (Result<String, Error>) -> Void) {
        Self.queue.async {
            let result = Result { try self.readNow() }
            DispatchQueue.main.async { done(result) }
        }
    }

    private func readNow() throws -> String {
        var refused: NSError?, result: Result<(text: String, data: Data), Error> = .failure(NoteError.missing)
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &refused) { place in result = Result { try NoteIO.read(place) } }
        if let refused { throw refused }
        let (text, data) = try result.get()
        known = data
        return text
    }

    /// Nil if the file is as it was last known here.
    func readIfChanged(then done: @escaping (Result<String, Error>?) -> Void) {
        Self.queue.async {
            var result: Result<String, Error>?
            do { if try NoteIO.readData(self.url, limit: NoteIO.maxBytes) != self.known { result = Result { try self.readNow() } } } catch { result = .failure(error) }
            DispatchQueue.main.async { done(result) }
        }
    }

    func write(_ text: String, then done: @escaping (Outcome) -> Void) {
        Self.queue.async {
            let outcome = self.writeNow(Data(text.utf8))
            DispatchQueue.main.async { done(outcome) }
        }
    }

    private func writeNow(_ data: Data) -> Outcome {
        do {
            let onDisk: Data?
            do { onDisk = try NoteIO.readData(url) } catch NoteError.missing { onDisk = nil }
            // A note that has gone is made again, so that nothing typed is lost.
            if let onDisk, onDisk != known, onDisk != data {
                guard let text = String(validating: onDisk, as: UTF8.self) else { throw NoteError.notText }
                let copy = NoteIO.freeURL(in: url.deletingLastPathComponent(), base: "\(url.deletingPathExtension().lastPathComponent) (conflict \(Day.today().text))", ext: url.pathExtension)
                try NoteIO.write(data, to: copy)
                known = onDisk
                return .conflict(copy: copy, onDisk: text)
            }
            if onDisk != data { try NoteIO.write(data, to: url) }
            known = data
            return .saved
        } catch { return .failed(error) }
    }

    /// Writes with no questions asked, for a copy made just before.
    func overwrite(_ text: String) { Self.queue.async { try? NoteIO.write(Data(text.utf8), to: self.url) } }

    /// Call on the queue, so that no save goes to the old place.
    func moved(to url: URL) { self.url = url }

    // MARK: Notes that are not open

    /// Changes a note on disk. `done` is told whether there was anything to change.
    static func edit(_ url: URL, _ make: @escaping ([UInt16]) -> TextEdit?, then done: @escaping (Result<Bool, Error>) -> Void) {
        queue.async {
            let result = Result { () throws -> Bool in
                let (text, data) = try NoteIO.read(url), units = Array(text.utf16)
                // Leave the note alone if something else changed it just now.
                guard let change = make(units), try NoteIO.readData(url) == data else { return false }
                try NoteIO.write(Data(String(decoding: TextEdit.apply([change], to: units), as: UTF16.self).utf8), to: url)
                return true
            }
            DispatchQueue.main.async { done(result) }
        }
    }
}
