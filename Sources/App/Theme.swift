import AppKit

/// The parts of the window a theme can colour. The names are the keys used in theme files.
enum ThemeColor: String, CaseIterable {
    case background, text, secondary, heading, link, missingLink, accent, marks
    case codeText, codeBackground, highlight, line, selection, chrome, sidebar
}

struct ThemeError: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

/// Colours, fonts and spacing, read from a JSON file. A theme is only data: it has no
/// way to hold code, or to name a file or web address.
struct Theme {
    /// The layout of a theme file. Everything but the name can be left out.
    private struct File: Decodable {
        struct Font: Decodable {
            var body, mono: String?
            var size, lineSpacing, columnWidth: Double?
        }
        var name: String
        var font: Font?
        var light, dark: [String: String]?
    }

    static let maxBytes = 64 * 1024
    /// The system's own colours and fonts.
    static let plain = Theme()
    static var current: Theme { ThemeStore.shared.current }

    let name: String
    let bodyFont: String
    let monoFont: String
    let size: CGFloat
    let lineSpacing: CGFloat
    let columnWidth: CGFloat
    private let colors: [ThemeColor: NSColor]

    private init() {
        name = "Plain"
        bodyFont = "system"
        monoFont = "mono"
        size = 15
        lineSpacing = 3
        columnWidth = 720
        colors = [:]
    }

    init(json: Data) throws {
        let file: File
        do { file = try JSONDecoder().decode(File.self, from: json) } catch {
            throw ThemeError("This is not a Ragstone theme. It should be a JSON file with a “name”, and “light” and “dark” colours.")
        }
        name = file.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...60).contains(name.count), !name.contains(where: \.isNewline) else { throw ThemeError("The theme’s name must have 1 to 60 characters.") }
        func number(_ value: Double?, _ range: ClosedRange<Double>, or fallback: Double) -> CGFloat {
            CGFloat(min(max(value ?? fallback, range.lowerBound), range.upperBound))
        }
        bodyFont = file.font?.body ?? "system"
        monoFont = file.font?.mono ?? "mono"
        size = number(file.font?.size, 10...32, or: 15)
        lineSpacing = number(file.font?.lineSpacing, 0...20, or: 3)
        columnWidth = number(file.font?.columnWidth, 400...1600, or: 720)

        let light = try file.light.map { try Self.palette($0, "light") }
        let dark = try file.dark.map { try Self.palette($0, "dark") }
        var colors: [ThemeColor: NSColor] = [:]
        for role in ThemeColor.allCases {
            let plain = Self.plainColor(role)
            // Follows light and dark mode by itself, with no need to restyle the text.
            colors[role] = NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                return (isDark ? dark : light)?[role] ?? plain
            }
        }
        self.colors = colors
    }

    func color(_ role: ThemeColor) -> NSColor { colors[role] ?? Self.plainColor(role) }

    /// Plain keeps the system's translucent sidebar.
    var hasOwnChrome: Bool { !colors.isEmpty }

    // MARK: Colours

    private static func palette(_ raw: [String: String], _ mode: String) throws -> [ThemeColor: NSColor] {
        var p: [ThemeColor: NSColor] = [:]
        for (key, value) in raw {
            guard let role = ThemeColor(rawValue: key) else { throw ThemeError("“\(key)” in the \(mode) colours is not something a theme can colour.") }
            guard let color = NSColor(hex: value) else { throw ThemeError("“\(value)” for \(key) in the \(mode) colours is not a colour. Use a form like #3A5F7D.") }
            p[role] = color
        }
        guard let text = p[.text], let background = p[.background] else { throw ThemeError("The \(mode) colours need both “text” and “background”.") }
        // Anything left out is worked out from what is there, so that it always fits.
        func fill(_ role: ThemeColor, _ color: NSColor?) { if p[role] == nil { p[role] = color } }
        fill(.secondary, text.withAlphaComponent(0.65))
        fill(.heading, text)
        fill(.link, .linkColor)
        fill(.missingLink, p[.secondary])
        fill(.accent, p[.link])
        fill(.marks, text.withAlphaComponent(0.35))
        fill(.codeText, text)
        fill(.codeBackground, text.withAlphaComponent(0.06))
        fill(.highlight, NSColor.systemYellow.withAlphaComponent(0.35))
        fill(.line, text.withAlphaComponent(0.15))
        fill(.selection, p[.accent]?.withAlphaComponent(0.25))
        fill(.chrome, background)
        fill(.sidebar, p[.chrome])
        return p
    }

    private static func plainColor(_ role: ThemeColor) -> NSColor {
        switch role {
        case .background: .textBackgroundColor
        case .text, .heading, .codeText: .textColor
        case .secondary, .missingLink: .secondaryLabelColor
        case .link: .linkColor
        case .accent: .controlAccentColor
        case .marks: .tertiaryLabelColor
        case .codeBackground: .quaternarySystemFill
        case .highlight: .systemYellow.withAlphaComponent(0.35)
        case .line: .separatorColor
        case .selection: .selectedTextBackgroundColor
        case .chrome, .sidebar: .windowBackgroundColor
        }
    }

    // MARK: Fonts

    /// "system", "serif", "rounded", "mono", or the name of a font family on this Mac.
    /// A font that is not installed falls back to the system's.
    func font(_ size: CGFloat, mono: Bool, bold: Bool, italic: Bool) -> NSFont {
        let family = mono ? monoFont : bodyFont
        let weight: NSFont.Weight = bold ? .bold : .regular
        let system = NSFont.systemFont(ofSize: size, weight: weight)
        let designs: [String: NSFontDescriptor.SystemDesign] = ["serif": .serif, "rounded": .rounded]
        var font = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: weight) : system
        if family == "mono" {
            font = .monospacedSystemFont(ofSize: size, weight: weight)
        } else if let design = designs[family], let descriptor = system.fontDescriptor.withDesign(design) {
            font = NSFont(descriptor: descriptor, size: size) ?? font
        } else if family != "system",
                  let named = NSFontManager.shared.font(withFamily: family, traits: bold ? .boldFontMask : [], weight: bold ? 9 : 5, size: size) {
            font = named
        }
        guard italic else { return font }
        let traits = font.fontDescriptor.symbolicTraits.union(.italic)
        return NSFont(descriptor: font.fontDescriptor.withSymbolicTraits(traits), size: size) ?? font
    }
}

extension NSColor {
    /// #RRGGBB, or #RRGGBBAA to let what is behind show through.
    convenience init?(hex: String) {
        let digits = hex.dropFirst()
        guard hex.hasPrefix("#"), digits.count == 6 || digits.count == 8, digits.allSatisfy(\.isHexDigit),
              let value = UInt64(digits, radix: 16) else { return nil }
        let v = digits.count == 6 ? value << 8 | 0xFF : value
        func part(_ shift: UInt64) -> CGFloat { CGFloat(v >> shift & 0xFF) / 255 }
        self.init(srgbRed: part(24), green: part(16), blue: part(8), alpha: part(0))
    }
}
