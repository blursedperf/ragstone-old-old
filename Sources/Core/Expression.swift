import Foundation

/// What a database's filters and formulas are written in, the same as Obsidian's Bases:
///
///     status == "done"      note.due < today()      file.inFolder("Torts")      topics.contains("duty")
///
/// It is read here and worked out over a note's values. No code is ever made or run from it.
indirect enum Expression: Equatable {
    case value(DataValue), name(String, Int), list([Expression])
    case member(Expression, String, Int), index(Expression, Expression), call(Expression, [Expression], Int)
    case not(Expression), minus(Expression), pair(String, Expression, Expression)

    private static var known: [String: Result<Expression, ExpressionError>] = [:]

    /// Reads each expression once, as the same filter runs over every note. Only use it from the main thread.
    static func read(_ text: String) throws -> Expression {
        if let found = known[text] { return try found.get() }
        let found = Result { () throws(ExpressionError) in try ExpressionReader.read(text) }
        if known.count > 500 { known = [:] }
        known[text] = found
        return try found.get()
    }
}

struct ExpressionError: LocalizedError, Equatable {
    var message: String
    /// Where it went wrong, in characters.
    var at: Int
    var errorDescription: String? { message }
    init(_ message: String, _ at: Int = 0) { (self.message, self.at) = (message, at) }
}

private struct ExpressionReader {
    private enum Token: Equatable { case number(Double), text(String), name(String), mark(String), end }
    private static let marks = ["==", "!=", ">=", "<=", "&&", "||", ">", "<", "!", "+", "-", "*", "/", "%", "(", ")", "[", "]", ".", ","]
    /// From the loosest.
    private static let levels = [["||"], ["&&"], ["==", "!=", ">", "<", ">=", "<="], ["+", "-"], ["*", "/", "%"]]
    private static let longest = 10_000, deepest = 60

    private var tokens: [(token: Token, at: Int)] = []
    private var i = 0, depth = 0
    private var token: Token { tokens[i].token }
    private var at: Int { tokens[i].at }

    static func read(_ text: String) throws(ExpressionError) -> Expression {
        guard text.utf8.count <= longest else { throw ExpressionError("It is too long") }
        var reader = ExpressionReader()
        try reader.split(Array(text))
        let tree = try reader.level(0)
        guard reader.token == .end else { throw reader.unexpected() }
        return tree
    }

    private mutating func split(_ s: [Character]) throws(ExpressionError) {
        var i = 0
        while i < s.count {
            let c = s[i], start = i
            if c.isWhitespace { i += 1; continue }
            if c.isASCII, c.isNumber {
                while i < s.count, s[i].isASCII, s[i].isNumber || (s[i] == "." && i + 1 < s.count && s[i + 1].isNumber && !s[start..<i].contains(".")) { i += 1 }
                tokens.append((.number(Double(String(s[start..<i])) ?? 0), start))
            } else if c == "\"" || c == "'" {
                var text = ""
                i += 1
                while i < s.count, s[i] != c {
                    if s[i] == "\\", i + 1 < s.count { i += 1 }
                    text.append(s[i])
                    i += 1
                }
                guard i < s.count else { throw ExpressionError("A quote is not closed", start) }
                i += 1
                tokens.append((.text(text), start))
            } else if c.isLetter || c == "_" || c == "$" {
                while i < s.count, s[i].isLetter || s[i].isNumber || s[i] == "_" || s[i] == "$" { i += 1 }
                tokens.append((.name(String(s[start..<i])), start))
            } else {
                guard let mark = Self.marks.first(where: { Array($0) == Array(s[i..<min(s.count, i + $0.count)]) }) else { throw ExpressionError("“\(c)” is not understood", start) }
                tokens.append((.mark(mark), start))
                i += mark.count
            }
        }
        tokens.append((.end, s.count))
    }

    private func unexpected() -> ExpressionError {
        switch token {
        case .end: ExpressionError("The expression ends too soon", at)
        case .text(let s), .name(let s), .mark(let s): ExpressionError("“\(s)” is not expected here", at)
        case .number(let n): ExpressionError("“\(DataValue.number(n).text)” is not expected here", at)
        }
    }

    private mutating func take(_ mark: String) -> Bool {
        guard token == .mark(mark) else { return false }
        i += 1
        return true
    }

    private mutating func need(_ mark: String) throws(ExpressionError) { if !take(mark) { throw ExpressionError("Expected “\(mark)”", at) } }

    private mutating func level(_ n: Int) throws(ExpressionError) -> Expression {
        guard n < Self.levels.count else { return try single() }
        var left = try level(n + 1), length = 0
        while case .mark(let mark) = token, Self.levels[n].contains(mark) {
            length += 1
            guard length < 500 else { throw ExpressionError("It is too long", at) }
            i += 1
            left = .pair(mark, left, try level(n + 1))
        }
        return left
    }

    private mutating func single() throws(ExpressionError) -> Expression {
        depth += 1
        defer { depth -= 1 }
        guard depth < Self.deepest else { throw ExpressionError("There are too many levels", at) }
        if take("!") { return .not(try single()) }
        if take("-") { return .minus(try single()) }
        var tree = try first(), length = 0
        while true {
            length += 1
            guard length < 100 else { throw ExpressionError("It is too long", at) }
            let place = at
            if take(".") {
                guard case .name(let name) = token else { throw ExpressionError("Expected a name after “.”", at) }
                tree = .member(tree, name, at)
                i += 1
            } else if take("[") {
                tree = .index(tree, try level(0))
                try need("]")
            } else if take("(") { tree = .call(tree, try items(")"), place) } else { return tree }
        }
    }

    private mutating func items(_ close: String) throws(ExpressionError) -> [Expression] {
        if take(close) { return [] }
        var out = [try level(0)]
        while take(",") { out.append(try level(0)) }
        try need(close)
        return out
    }

    private mutating func first() throws(ExpressionError) -> Expression {
        let now = token, place = at
        guard now != .end else { throw unexpected() }
        i += 1
        switch now {
        case .number(let n): return .value(.number(n))
        case .text(let s): return .value(.text(s))
        case .name("true"): return .value(.flag(true))
        case .name("false"): return .value(.flag(false))
        case .name("null"): return .value(.none)
        case .name(let name): return .name(name, place)
        case .mark("("):
            let inside = try level(0)
            try need(")")
            return inside
        case .mark("["): return .list(try items("]"))
        default:
            i -= 1
            throw unexpected()
        }
    }
}
