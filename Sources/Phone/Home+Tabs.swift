import UIKit

/// Open files. Every file opens in its own tab, and one that is already open is brought forward.
extension Home {
    private static let key = "cofferTabs"

    func show(_ url: URL, isNew: Bool = true) {
        if !tabs.contains(url) { tabs.append(url) }
        if shown != url { page?.save(); view.endEditing(true) }
        if pages[url] == nil { pages[url] = makePage(url) }
        shown = url
        if isNew { history.visit(url) }
        path(url).map { usage.record(.note, $0) }
        update()
        saveTabs()
    }

    private func makePage(_ url: URL) -> Page {
        let page = Page.make(for: url)
        guard let note = page as? NotePage else { return page }
        note.finder = finder
        note.tools.names = { [weak self] in self?.linkNames ?? [] }
        note.onFollow = { [weak self, unowned note] in self?.follow($0, from: note.url) }
        note.onOpen = { [weak self, unowned note] in self?.open($0, from: note.url) }
        note.onSave = { [weak self] in self?.indexer?.refresh() }
        note.onGone = { [weak self, unowned note] error in
            self?.close(note.url)
            if error as? NoteError != .missing { self?.tell("“\(note.url.lastPathComponent)” could not be opened", error.localizedDescription) }
        }
        return page
    }

    func close(_ url: URL) {
        guard let n = tabs.firstIndex(of: url) else { return }
        pages[url]?.save()
        // The page lives until its save has finished.
        let old = pages.removeValue(forKey: url)
        NoteFile.queue.async { DispatchQueue.main.async { _ = old } }
        tabs.remove(at: n)
        guard shown == url else { update(); return saveTabs() }
        shown = nil
        if tabs.isEmpty { update(); saveTabs() } else { show(tabs[min(n, tabs.count - 1)]) }
    }

    func go(back: Bool) {
        var next = history
        // Files that have gone since are passed over.
        while let url = next.go(back: back) {
            guard let path = path(url), finder?.file(at: path) != nil else { continue }
            history = next
            return show(url, isNew: false)
        }
    }

    func showTabs() {
        view.endEditing(true)
        present(TabsSheet(self), animated: UIView.areAnimationsEnabled)
    }

    // MARK: For next time

    /// By where each Coffer is.
    func saveTabs() {
        guard finder != nil else { return }
        var all = UserDefaults.standard.dictionary(forKey: Self.key) ?? [:]
        all[place] = ["files": tabs.compactMap(path), "shown": shown.flatMap(path) ?? ""] as [String: Any]
        UserDefaults.standard.set(all, forKey: Self.key)
    }

    func forgetTabs(of place: String) {
        var all = UserDefaults.standard.dictionary(forKey: Self.key) ?? [:]
        all[place] = nil
        UserDefaults.standard.set(all, forKey: Self.key)
    }

    func restoreTabs() {
        guard let finder, let saved = UserDefaults.standard.dictionary(forKey: Self.key)?[place] as? [String: Any] else { return }
        tabs = (saved["files"] as? [String] ?? []).compactMap(finder.file)
        if let last = (saved["shown"] as? String).flatMap(finder.file), tabs.contains(last) { show(last) } else if let last = tabs.last { show(last) }
    }
}
