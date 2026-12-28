import Foundation

/// How long a note is, leaving out its properties.
struct WordCount: Equatable {
    var words = 0
    var characters = 0

    init(words: Int, characters: Int) { (self.words, self.characters) = (words, characters) }

    /// A word is anything between spaces with a letter or number in it.
    init(_ text: String) {
        var start = text.startIndex
        if text.hasPrefix("---\n"), let end = text.range(of: "\n---\n", range: text.index(text.startIndex, offsetBy: 3)..<text.endIndex) { start = end.upperBound }
        var isWord = false
        for c in text[start...].unicodeScalars {
            if c.value < 128 ? (c.value == 32 || (9...13).contains(c.value)) : c.properties.isWhitespace {
                if isWord { words += 1 }
                isWord = false
            } else if !isWord {
                isWord = c.value < 128 ? (48...57).contains(c.value) || (65...90).contains(c.value) || (97...122).contains(c.value) : c.properties.isAlphabetic || c.properties.numericType != nil
            }
            if c != "\n", c != "\r" { characters += 1 }
        }
        if isWord { words += 1 }
    }
}
