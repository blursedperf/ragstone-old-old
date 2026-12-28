import AppKit

/// The parts of the window a theme can colour. The names are the keys used in theme files.
enum ThemeColor: String, CaseIterable {
    // The page
    case background, text, secondary, faint, heading, heading2, heading3, heading4, heading5, heading6, strong, emphasis
    case link, missingLink, accent, marks, codeText, codeBackground, highlight, selection
    /// Behind something chosen, and the text on it.
    case fill, onFill
    // Lines, bars and the Drawbridge
    case line, hairline, chrome, sidebar, topBar
    /// The Drawbridge's button in the top bar.
    case button, buttonText, buttonLine, buttonKey

    static func heading(_ level: Int) -> ThemeColor { [.heading, .heading2, .heading3, .heading4, .heading5, .heading6][min(max(level, 1), 6) - 1] }
}

typealias Palette = [ThemeColor: NSColor]

struct ThemeError: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

/// How tabs are drawn. Joined tabs run into the page below them, as in Reedlight.
struct TabStyle: Equatable {
    enum Shape: String, CaseIterable { case joined, pills }
    var shape = Shape.joined
    var corner: CGFloat = 6
    /// The most a tab takes. They narrow together as more are opened.
    var width: CGFloat = 200
    var height: CGFloat = 34
}

/// Colours, fonts, spacing and tabs, read from a JSON file. A theme is only data: it has no
/// way to hold code, or to name a file or web address.
struct Theme {
    /// The layout of a theme file. Everything but the name can be left out.
    private struct File: Decodable {
        struct Font: Decodable {
            var body, mono: String?
            var size, lineSpacing, columnWidth: Double?
        }
        struct Tabs: Decodable {
            var style: String?
            var corner, width, height: Double?
        }
        struct Modes: Decodable { var light, dark: [String: String]? }
        var name: String
        var font: Font?
        var tabs: Tabs?
        var light, dark: [String: String]?
        var drawbridge: Modes?
    }

    static let maxBytes = 64 * 1024
    /// The system's own colours and fonts.
    static let system = Theme()
    static var current: Theme { ThemeStore.shared.current }
    /// As above, but with the colours for what is in the Drawbridge.
    static var drawbridge: Theme { ThemeStore.shared.drawbridge }

    let name: String
    private(set) var bodyFont = "system"
    private(set) var monoFont = "mono"
    private(set) var size: CGFloat = 15
    private(set) var lineSpacing: CGFloat = 3
    private(set) var columnWidth: CGFloat = 720
    var tabs = TabStyle()
    /// Nil if the theme has no colours for that mode.
    private(set) var light, dark: Palette?
    /// The Drawbridge's own colours, if they are not the page's.
    private(set) var drawbridgeLight, drawbridgeDark: Palette?
    private var colors: Palette = [:]

    private init() {
        name = "System"
        tabs.shape = .pills
    }

    init(json: Data) throws {
        let file: File
        do { file = try JSONDecoder().decode(File.self, from: json) } catch {
            throw ThemeError("This is not a Ragstone theme. It should be a JSON file with a “name”, and “light” and “dark” colours.")
        }
        name = file.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...60).contains(name.count), !name.contains(where: \.isNewline) else { throw ThemeError("The theme’s name must have 1 to 60 characters.") }
        func number(_ value: Double?, _ range: ClosedRange<Double>, or fallback: CGFloat) -> CGFloat {
            CGFloat(min(max(value ?? fallback, range.lowerBound), range.upperBound))
        }
        bodyFont = file.font?.body ?? bodyFont
        monoFont = file.font?.mono ?? monoFont
        size = number(file.font?.size, 10...32, or: size)
        lineSpacing = number(file.font?.lineSpacing, 0...20, or: lineSpacing)
        columnWidth = number(file.font?.columnWidth, 400...1600, or: columnWidth)
        if let style = file.tabs?.style {
            guard let shape = TabStyle.Shape(rawValue: style) else { throw ThemeError("“\(style)” is not a style of tab. Use “joined” or “pills”.") }
            tabs.shape = shape
        }
        tabs.corner = number(file.tabs?.corner, 0...14, or: tabs.corner)
        tabs.width = number(file.tabs?.width, 100...400, or: tabs.width)
        tabs.height = number(file.tabs?.height, 28...48, or: tabs.height)
        light = try file.light.map { try Self.palette($0, "light") }
        dark = try file.dark.map { try Self.palette($0, "dark") }
        guard light != nil || dark != nil else { throw ThemeError("The theme needs “light” colours, “dark” colours, or both.") }
        drawbridgeLight = try file.drawbridge?.light.map { try Self.palette($0, "Drawbridge’s light") }
        drawbridgeDark = try file.drawbridge?.dark.map { try Self.palette($0, "Drawbridge’s dark") }
    }

    /// What is on screen: one theme's light colours and another's dark ones, with the fonts and
    /// tabs of whichever is showing. Nil stands for the system's colours.
    init(_ shown: Theme, light: Palette?, dark: Palette?) {
        self = shown
        (self.light, self.dark) = (light, dark)
        for role in ThemeColor.allCases {
            let plain = Self.plainColor(role)
            // Follows light and dark mode by itself, with no need to restyle the text.
            colors[role] = NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                return (isDark ? dark : light)?[role] ?? plain
            }
        }
    }

    /// The system's colours suit both modes.
    func has(dark isDark: Bool) -> Bool { name == Self.system.name || (isDark ? dark : light) != nil }

    func color(_ role: ThemeColor) -> NSColor { colors[role] ?? Self.plainColor(role) }

    /// Between two colours, for what is drawn now.
    func blend(_ a: ThemeColor, _ part: CGFloat, into b: ThemeColor) -> NSColor {
        guard let a = color(a).usingColorSpace(.sRGB), let b = color(b).usingColorSpace(.sRGB) else { return color(b) }
        return b.blended(withFraction: part, of: a) ?? b
    }

    // MARK: Colours

    private static func palette(_ raw: [String: String], _ mode: String) throws -> Palette {
        var p: Palette = [:]
        for (key, value) in raw {
            guard let role = ThemeColor(rawValue: key) else { throw ThemeError("“\(key)” in the \(mode) colours is not something a theme can colour.") }
            guard let color = NSColor(hex: value) else { throw ThemeError("“\(value)” for \(key) in the \(mode) colours is not a colour. Use a form like #3A5F7D.") }
            p[role] = color
        }
        guard let text = p[.text], let background = p[.background] else { throw ThemeError("The \(mode) colours need both “text” and “background”.") }
        // Anything left out is worked out from what is there, so that it always fits.
        func fill(_ role: ThemeColor, _ color: NSColor?) { if p[role] == nil { p[role] = color } }
        fill(.secondary, text.withAlphaComponent(0.65))
        fill(.faint, p[.secondary])
        fill(.heading, text)
        for role in [ThemeColor.heading2, .heading3, .heading4, .heading5] { fill(role, p[.heading]) }
        fill(.heading6, p[.secondary])
        fill(.strong, text)
        fill(.emphasis, text)
        fill(.link, .linkColor)
        fill(.missingLink, p[.secondary])
        fill(.accent, p[.link])
        fill(.fill, p[.accent])
        fill(.onFill, background)
        fill(.marks, text.withAlphaComponent(0.35))
        fill(.codeText, text)
        fill(.codeBackground, text.withAlphaComponent(0.06))
        fill(.highlight, NSColor.systemYellow.withAlphaComponent(0.35))
        fill(.line, text.withAlphaComponent(0.15))
        fill(.hairline, p[.line])
        fill(.selection, p[.accent]?.withAlphaComponent(0.25))
        fill(.chrome, background)
        fill(.sidebar, p[.chrome])
        fill(.topBar, p[.chrome])
        fill(.button, background)
        fill(.buttonText, p[.secondary])
        fill(.buttonLine, p[.line])
        fill(.buttonKey, p[.buttonText])
        return p
    }

    private static func plainColor(_ role: ThemeColor) -> NSColor {
        switch role {
        case .background, .button: .textBackgroundColor
        case .text, .heading, .heading2, .heading3, .heading4, .heading5, .strong, .emphasis, .codeText: .textColor
        case .secondary, .faint, .heading6, .missingLink, .buttonText, .buttonKey: .secondaryLabelColor
        case .link: .linkColor
        case .accent, .fill: .controlAccentColor
        case .onFill: .alternateSelectedControlTextColor
        case .marks: .tertiaryLabelColor
        case .codeBackground: .quaternarySystemFill
        case .highlight: .systemYellow.withAlphaComponent(0.35)
        case .line, .hairline, .buttonLine: .separatorColor
        case .selection: .selectedTextBackgroundColor
        case .chrome, .sidebar, .topBar: .windowBackgroundColor
        }
    }
}
