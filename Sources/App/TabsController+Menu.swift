import AppKit

/// The menu of a tab, or of a loose page's spine.
extension TabsController {
    func menu(for index: Int) -> NSMenu {
        let menu = NSMenu()
        menu.allowsContextMenuPlugIns = false
        func add(_ title: String, _ work: @escaping () -> Void) {
            let item = WorkItem(title, work)
            menu.addItem(item)
        }
        add("Close Tab") { [weak self] in self?.close(index) }
        if tabs.count > 1 { add("Close Other Tabs") { [weak self] in self?.closeOthers(index) } }
        menu.addItem(.separator())
        add("Split Right") { [weak self] in self?.onSplit(index, .right) }
        add("Split Down") { [weak self] in self?.onSplit(index, .down) }
        menu.addItem(.separator())
        add(isLooseleaf ? "Turn Off Looseleaf Tabs" : "Looseleaf Tabs") { [weak self] in self?.isLooseleaf.toggle() }
        return menu
    }
}

/// A menu item that carries what it does.
private final class WorkItem: NSMenuItem {
    private var work: () -> Void = {}
    convenience init(_ title: String, _ work: @escaping () -> Void) {
        self.init(title: title, action: #selector(run), keyEquivalent: "")
        self.work = work
        target = self
    }
    @objc private func run() { work() }
}
