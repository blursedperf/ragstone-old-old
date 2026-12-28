import Foundation

/// How well a few typed letters fit a name. "gp" and "gar pl" both fit "Garden plan": each run
/// of letters has to begin where a word does, so that odd letters here and there do not count.
enum WordMatch {
    /// Higher is better. Nil if it does not fit.
    static func score(_ typed: String, _ name: String) -> Double? {
        let q = SearchText.fold(String(typed.prefix(60))).filter(SearchText.isWord)
        let t = Array(SearchText.fold(name).prefix(200))
        guard !q.isEmpty else { return nil }
        // As typed, somewhere in the name.
        let whole = SearchText.fold(typed.trimmingCharacters(in: .whitespaces))
        if let at = t.firstRange(of: whole)?.lowerBound { return 1000 - Double(at) - Double(t.count - whole.count) / 100 }

        let isStart = t.indices.map { SearchText.isWord(t[$0]) && ($0 == 0 || !SearchText.isWord(t[$0 - 1])) }
        // best[j]: the best score with the letters so far matched and the last of them at j.
        var best = [Double?](repeating: nil, count: t.count)
        for (n, letter) in q.enumerated() {
            var next = [Double?](repeating: nil, count: t.count)
            var before: Double? // the best that ends anywhere before j
            for j in t.indices {
                if t[j] == letter {
                    let carriedOn = j > 0 && n > 0 ? best[j - 1].map { $0 + 5 } : nil
                    let jumped = isStart[j] ? (n == 0 ? 3 : before.map { $0 + 3 }) : nil
                    next[j] = [carriedOn, jumped].compactMap { $0 }.max()
                }
                before = [before, best[j]].compactMap { $0 }.max()
            }
            best = next
        }
        return best.compactMap { $0 }.max().map { $0 - Double(t.count) / 100 }
    }

    /// The best score against several names for one thing. The first name counts most.
    static func score(_ typed: String, anyOf names: [String]) -> Double? {
        names.enumerated().compactMap { n, name in score(typed, name).map { $0 - Double(n * 2) } }.max()
    }
}
