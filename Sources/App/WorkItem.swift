import AppKit

/// A menu item that carries what it does.
final class WorkItem: NSMenuItem {
    private var work: () -> Void = {}
    convenience init(_ title: String, isOn: Bool = false, _ work: @escaping () -> Void) {
        self.init(title: title, action: #selector(run), keyEquivalent: "")
        self.work = work
        target = self
        state = isOn ? .on : .off
    }
    @objc private func run() { work() }
}
