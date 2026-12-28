import AppKit

/// Which shortcut each command has. Only the ones someone changed are saved.
final class ShortcutStore {
    static let changed = Notification.Name("shortcutsChanged")
    static let shared = ShortcutStore(.standard)
    private static let key = "shortcuts"

    private let defaults: UserDefaults
    /// By command. A nil shortcut means it was taken away.
    private var own: [String: Shortcut?] = [:]

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        let saved = defaults.dictionary(forKey: Self.key) as? [String: String] ?? [:]
        // In the order of the menus, so that a damaged file cannot give two commands one shortcut.
        for command in CommandList.all where !command.isFixed {
            guard let text = saved[command.id] else { continue }
            if text.isEmpty { own[command.id] = .some(nil) } else if let shortcut = Shortcut(saved: text) { own[command.id] = shortcut }
        }
        for command in CommandList.all where own[command.id] != nil {
            if let shortcut = shortcut(for: command), CommandList.all.contains(where: { $0.id != command.id && self.shortcut(for: $0) == shortcut }) {
                own[command.id] = nil
            }
        }
    }

    func shortcut(for command: Command) -> Shortcut? {
        if let own = own[command.id] { return own }
        return command.shortcut
    }

    func shortcut(for id: String) -> Shortcut? { CommandList.all.first { $0.id == id }.flatMap(shortcut) }

    func isChanged(_ command: Command) -> Bool { own[command.id] != nil }
    var hasChanges: Bool { !own.isEmpty }

    /// The command that has a shortcut now.
    func owner(of shortcut: Shortcut) -> Command? { CommandList.all.first { self.shortcut(for: $0) == shortcut } }

    /// Gives a command a shortcut, or none, and takes it from the command that had it.
    func set(_ shortcut: Shortcut?, for command: Command) {
        guard !command.isFixed else { return }
        if let shortcut {
            guard shortcut.problem == nil else { return }
            if let owner = owner(of: shortcut), owner.id != command.id {
                guard !owner.isFixed else { return }
                put(nil, owner)
            }
        }
        put(shortcut, command)
        save()
    }

    func restoreAll() {
        own = [:]
        save()
    }

    private func put(_ shortcut: Shortcut?, _ command: Command) {
        if shortcut == command.shortcut { own[command.id] = nil } else { own[command.id] = .some(shortcut) }
    }

    private func save() {
        defaults.set(own.mapValues { $0?.saved ?? "" }, forKey: Self.key)
        NotificationCenter.default.post(name: Self.changed, object: self)
    }
}

extension Shortcut {
    private static let codes: [String: Int] = {
        var codes = ["tab": 9, "return": 13, "space": 32, "delete": 8, "escape": 27, "up": NSUpArrowFunctionKey, "down": NSDownArrowFunctionKey,
                     "left": NSLeftArrowFunctionKey, "right": NSRightArrowFunctionKey, "home": NSHomeFunctionKey, "end": NSEndFunctionKey,
                     "pageup": NSPageUpFunctionKey, "pagedown": NSPageDownFunctionKey]
        for n in 1...20 { codes["f\(n)"] = NSF1FunctionKey + n - 1 }
        return codes
    }()

    /// For NSMenuItem.
    var keyEquivalent: String { Self.codes[key].flatMap { UnicodeScalar($0) }.map(String.init) ?? key }

    var flags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers.contains(.control) { flags.insert(.control) }
        if modifiers.contains(.option) { flags.insert(.option) }
        if modifiers.contains(.shift) { flags.insert(.shift) }
        if modifiers.contains(.command) { flags.insert(.command) }
        return flags
    }

    /// The key that was pressed, whatever Shift or Option made of it.
    init?(_ event: NSEvent) {
        guard event.type == .keyDown, let typed = event.characters(byApplyingModifiers: []), let code = typed.unicodeScalars.first else { return nil }
        var modifiers: Modifiers = []
        if event.modifierFlags.contains(.control) { modifiers.insert(.control) }
        if event.modifierFlags.contains(.option) { modifiers.insert(.option) }
        if event.modifierFlags.contains(.shift) { modifiers.insert(.shift) }
        if event.modifierFlags.contains(.command) { modifiers.insert(.command) }
        // The Delete key types 127, though menus call it 8.
        let value = code.value == 127 ? 8 : Int(code.value)
        self.init(Self.codes.first { $0.value == value }?.key ?? typed, modifiers)
    }
}
