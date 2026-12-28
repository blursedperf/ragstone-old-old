import AppKit
import UniformTypeIdentifiers

/// The View > Theme menu, filled in afresh each time it opens.
final class ThemeMenu: NSObject, NSMenuDelegate {
    static let shared = ThemeMenu()
    private var store: ThemeStore { .shared }

    static func make() -> NSMenu {
        let menu = NSMenu(title: "Theme")
        menu.delegate = shared
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector, _ value: String? = nil, on: Bool = false, to menu: NSMenu) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
            item.representedObject = value
            item.state = on ? .on : .off
        }
        for mode in ThemeStore.Mode.allCases { add(mode.title, #selector(chooseMode), mode.rawValue, on: mode == store.mode, to: menu) }
        menu.addItem(.separator())
        for (title, isDark) in [("In Light Mode", false), ("In Dark Mode", true)] {
            let sub = NSMenu(title: title), chosen = isDark ? store.dark : store.light
            for theme in store.themes(dark: isDark) { add(theme.name, isDark ? #selector(chooseDark) : #selector(chooseLight), theme.name, on: theme.name == chosen.name, to: sub) }
            menu.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = sub
        }
        menu.addItem(.separator())
        add("Import Theme…", #selector(importTheme), to: menu)
        add("Save a Copy to Edit…", #selector(exportTheme), to: menu)
        if store.added.contains(where: { $0.name == store.current.name }) { add("Remove “\(store.current.name)”", #selector(removeTheme), to: menu) }
    }

    @objc private func chooseLight(_ item: NSMenuItem) { (item.representedObject as? String).map { store.choose($0, dark: false) } }
    @objc private func chooseDark(_ item: NSMenuItem) { (item.representedObject as? String).map { store.choose($0, dark: true) } }

    @objc private func chooseMode(_ item: NSMenuItem) {
        if let mode = (item.representedObject as? String).flatMap(ThemeStore.Mode.init) { store.mode = mode }
    }

    @objc func importTheme() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.prompt = "Import"
        panel.message = "Choose a Ragstone theme file."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        attempt("The theme could not be imported") { try store.add(url) }
    }

    @objc func exportTheme() {
        guard let data = store.source(of: store.current.name) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "My Theme.json"
        panel.message = "Change the name and colours in this file, then import it."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        attempt("The theme could not be saved") { try data.write(to: url, options: .atomic) }
    }

    @objc private func removeTheme() { attempt("The theme could not be removed") { try store.remove(store.current.name) } }

    private func attempt(_ title: String, _ work: () throws -> Void) {
        do { try work() } catch {
            let alert = NSAlert(error: error)
            alert.messageText = title
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }
}
