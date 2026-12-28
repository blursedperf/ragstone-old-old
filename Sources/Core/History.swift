import Foundation

/// The files that were shown, for Back and Forward.
struct History: Equatable {
    private static let limit = 100
    private var places: [URL] = []
    private var at = -1

    var canGoBack: Bool { at > 0 }
    var canGoForward: Bool { at + 1 < places.count }

    /// Going somewhere new forgets what was ahead.
    mutating func visit(_ url: URL) {
        guard places.isEmpty || places[at] != url else { return }
        places = Array((places.prefix(at + 1) + [url]).suffix(Self.limit))
        at = places.count - 1
    }

    mutating func go(back: Bool) -> URL? {
        guard back ? canGoBack : canGoForward else { return nil }
        at += back ? -1 : 1
        return places[at]
    }

    /// Follows files that moved. Nil for one that has gone.
    mutating func update(_ now: (URL) -> URL?) {
        var new: [URL] = [], place = -1
        for (n, url) in places.enumerated() {
            if let url = now(url), new.last != url { new.append(url) }
            if n == at { place = new.count - 1 }
        }
        (places, at) = (new, new.isEmpty ? -1 : max(place, 0))
    }
}
