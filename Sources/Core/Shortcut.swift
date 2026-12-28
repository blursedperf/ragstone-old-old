import Foundation

/// A key with the modifiers held down with it, such as ⇧⌘E.
struct Shortcut: Hashable {
    struct Modifiers: OptionSet, Hashable {
        let rawValue: Int
        static let control = Modifiers(rawValue: 1)
        static let option = Modifiers(rawValue: 2)
        static let shift = Modifiers(rawValue: 4)
        static let command = Modifiers(rawValue: 8)
    }

    /// What the key types without Shift, in lower case, or the name of a key that types nothing.
    let key: String
    let modifiers: Modifiers

    init(_ key: String, _ modifiers: Modifiers = .command) {
        self.key = key.lowercased()
        self.modifiers = modifiers
    }

    /// Named keys, with how they are shown.
    static let namedKeys: [String: String] = {
        var keys = ["tab": "⇥", "return": "↩", "space": "Space", "delete": "⌫", "escape": "⎋", "left": "←", "right": "→", "up": "↑", "down": "↓",
                    "home": "↖", "end": "↘", "pageup": "⇞", "pagedown": "⇟"]
        for n in 1...20 { keys["f\(n)"] = "F\(n)" }
        return keys
    }()

    private static let names: [(Modifiers, name: String, symbol: String)] = [
        (.control, "ctrl", "⌃"), (.option, "opt", "⌥"), (.shift, "shift", "⇧"), (.command, "cmd", "⌘"),
    ]

    /// As shown in menus.
    var symbols: String {
        Self.names.filter { modifiers.contains($0.0) }.map(\.symbol).joined() + (Self.namedKeys[key] ?? key.uppercased())
    }

    // MARK: Saving

    /// As saved in settings: "shift+cmd+e".
    var saved: String { (Self.names.filter { modifiers.contains($0.0) }.map(\.name) + [key]).joined(separator: "+") }

    init?(saved: String) {
        guard saved.count < 40 else { return nil }
        var rest = Substring(saved), modifiers: Modifiers = []
        for (modifier, name, _) in Self.names where rest.hasPrefix(name + "+") {
            rest = rest.dropFirst(name.count + 1)
            modifiers.insert(modifier)
        }
        self.init(String(rest), modifiers)
        guard problem == nil else { return nil }
    }

    // MARK: What can be used

    /// Why this cannot be a command's shortcut, or nil if it can.
    var problem: String? {
        guard Self.namedKeys[key] != nil || (key.count == 1 && key.unicodeScalars.allSatisfy { $0.value > 32 && $0.value != 127 && !(0xF700...0xF8FF).contains($0.value) }) else {
            return "That key can’t be used."
        }
        let isFunctionKey = Self.namedKeys[key]?.hasPrefix("F") == true
        guard isFunctionKey || !modifiers.isDisjoint(with: [.command, .control]) else { return "Hold down ⌘ or ⌃ as well, so that the key still types." }
        if let use = Self.taken[self] { return "\(symbols) is used \(use)." }
        return nil
    }

    /// Shortcuts that macOS keeps, or that move around in text.
    private static let taken: [Shortcut: String] = {
        var taken: [Shortcut: String] = [
            Shortcut("tab"): "to switch apps", Shortcut("tab", [.shift, .command]): "to switch apps",
            Shortcut("space"): "by Spotlight", Shortcut("space", [.option, .command]): "by Spotlight",
            Shortcut("space", .control): "to switch input sources",
            Shortcut("`"): "to switch windows", Shortcut("escape", [.option, .command]): "to force apps to quit",
            Shortcut("/", [.shift, .command]): "to search the menus",
            Shortcut("q", [.control, .command]): "to lock the screen", Shortcut("q", [.shift, .command]): "to log out",
        ]
        for n in 3...5 { taken[Shortcut("\(n)", [.shift, .command])] = "to take pictures of the screen" }
        for key in ["left", "right", "up", "down", "delete"] {
            for modifiers in [Modifiers.command, [.shift, .command]] { taken[Shortcut(key, modifiers)] = "for editing text" }
        }
        return taken
    }()
}
