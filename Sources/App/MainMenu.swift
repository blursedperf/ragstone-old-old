import AppKit

/// The menu bar, made from the list of commands.
final class MainMenu: NSObject {
    private let store: ShortcutStore
    let bar = NSMenu()

    init(_ store: ShortcutStore) {
        self.store = store
        super.init()
        for menu in CommandList.menus {
            let sub = NSMenu(title: menu.title)
            if menu.title == "View" {
                sub.addItem(withTitle: "Theme", action: nil, keyEquivalent: "").submenu = ThemeMenu.make()
                sub.addItem(.separator())
            }
            for (n, group) in menu.groups.enumerated() {
                if n > 0 { sub.addItem(.separator()) }
                group.map(Self.item).forEach(sub.addItem)
            }
            bar.addItem(withTitle: menu.title, action: nil, keyEquivalent: "").submenu = sub
            if menu.title == "Window" { NSApp.windowsMenu = sub }
        }
        showShortcuts()
        NotificationCenter.default.addObserver(self, selector: #selector(showShortcuts), name: ShortcutStore.changed, object: store)
    }

    private static func item(_ command: Command) -> NSMenuItem {
        let item = NSMenuItem(title: command.title, action: command.action, keyEquivalent: "")
        item.identifier = NSUserInterfaceItemIdentifier(command.id)
        item.tag = command.tag
        item.isHidden = command.isHidden
        item.allowsKeyEquivalentWhenHidden = command.isHidden
        return item
    }

    @objc private func showShortcuts() {
        let commands = Dictionary(uniqueKeysWithValues: CommandList.all.map { ($0.id, $0) })
        for item in bar.items.flatMap({ $0.submenu?.items ?? [] }) {
            guard let command = item.identifier.flatMap({ commands[$0.rawValue] }) else { continue }
            let shortcut = store.shortcut(for: command)
            item.keyEquivalent = shortcut?.keyEquivalent ?? ""
            item.keyEquivalentModifierMask = shortcut?.flags ?? []
        }
    }
}
