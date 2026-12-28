import UIKit

/// The one screen: a thin bar, the open file, and the Drawbridge's button at the bottom, in reach of a thumb.
final class Home: UIViewController {
    var folder: NotesFolder?
    /// Where it is, in words.
    var place = ""
    /// While the phone looks for iCloud Drive at launch.
    var isOpening = false
    var setAside: SetAsideWatch?
    var finder: FileFinder?
    var indexer: Indexer?
    let usage = Usage(.standard), pins = Pins(.standard), linkUpdater = LinkUpdater()
    let excerpts = ExcerptReader()
    /// What [[ suggests.
    var linkNames: [String] = []

    /// Open files, in the order they were opened, and the pages made for them so far.
    var tabs: [URL] = []
    var pages: [URL: Page] = [:]
    var shown: URL?
    var history = History()
    weak var drawbridge: DrawbridgeSheet?

    var page: Page? { shown.flatMap { pages[$0] } }
    var notePage: NotePage? { page as? NotePage }

    let content = UIView(), bar = HomeBar(), button = DrawbridgeButton()
    private let edge = Look.line()
    private var placeholder: Placeholder?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.add(content, bar, button, edge)
        let safe = view.safeAreaLayoutGuide
        // The keyboard may cover the button, but never the note.
        view.keyboardLayoutGuide.followsUndockedKeyboard = false
        let rest = content.bottomAnchor.constraint(equalTo: button.topAnchor)
        rest.priority = .defaultHigh
        NSLayoutConstraint.activate([
            bar.topAnchor.constraint(equalTo: safe.topAnchor), bar.leadingAnchor.constraint(equalTo: safe.leadingAnchor), bar.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            bar.heightAnchor.constraint(equalToConstant: 44),
            content.topAnchor.constraint(equalTo: bar.bottomAnchor), content.leadingAnchor.constraint(equalTo: safe.leadingAnchor), content.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            rest, content.bottomAnchor.constraint(lessThanOrEqualTo: button.topAnchor), content.bottomAnchor.constraint(lessThanOrEqualTo: view.keyboardLayoutGuide.topAnchor),
            button.leadingAnchor.constraint(equalTo: view.leadingAnchor), button.trailingAnchor.constraint(equalTo: view.trailingAnchor), button.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            button.topAnchor.constraint(equalTo: safe.bottomAnchor, constant: -Look.barHeight),
            edge.leadingAnchor.constraint(equalTo: view.leadingAnchor), edge.trailingAnchor.constraint(equalTo: view.trailingAnchor), edge.topAnchor.constraint(equalTo: button.topAnchor),
        ])
        button.addAction(UIAction { [weak self] _ in self?.openDrawbridge() }, for: .touchUpInside)
        bar.onBack = { [weak self] in self?.go(back: true) }
        bar.onForward = { [weak self] in self?.go(back: false) }
        bar.onTabs = { [weak self] in self?.showTabs() }
        bar.title.coffers = { [weak self] in self?.cofferMenu($0) ?? $0([]) }
        bar.menu = { [weak self] in self?.menu() ?? [] }
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        themeChanged()
        openLast()
    }

    @objc func themeChanged() {
        let theme = Theme.current
        view.backgroundColor = theme.color(.topBar)
        content.backgroundColor = theme.color(.background)
        edge.backgroundColor = theme.color(.line)
        bar.colour()
        button.colour()
        pages.values.filter(\.isViewLoaded).forEach { $0.themeChanged() }
        drawbridge?.themeChanged()
        update()
    }

    /// Shows the page chosen, or what to do if there is none.
    func update() {
        let titles = TabLabel.labels(for: tabs.map(TabItem.file), root: finder?.root)
        bar.show(title: shown.flatMap { tabs.firstIndex(of: $0) }.map { titles[$0].title }, coffer: finder?.root.lastPathComponent ?? "", tabs: tabs.count, history)
        bar.isHidden = finder == nil
        button.isHidden = finder == nil
        for child in children where child !== page { child.willMove(toParent: nil); child.view.removeFromSuperview(); child.removeFromParent() }
        placeholder?.removeFromSuperview()
        placeholder = nil
        if let page {
            guard page.parent == nil else { return }
            addChild(page)
            page.view.fill(content)
            page.didMove(toParent: self)
        } else {
            guard !isOpening || finder != nil else { return }
            let new = Placeholder(hasFolder: finder != nil, hasCloud: CofferPlaces.cloud != nil, onStart: { [weak self] in self?.start(inCloud: $0) }, onChoose: { [weak self] in self?.chooseFolder() },
                                  onRun: { [weak self] id in if let self { CommandList.all.first { $0.id == id }?.run(self) } })
            new.fill(content)
            placeholder = new
        }
    }

    // MARK: The Drawbridge

    func openDrawbridge(on slab: Slab? = nil, typing text: String = "") {
        guard finder != nil, drawbridge == nil else { return }
        view.endEditing(true)
        indexer?.refresh()
        let sheet = DrawbridgeSheet(self)
        if let slab { sheet.slab = slab }
        drawbridge = sheet
        sheet.type(text)
        present(sheet, animated: UIView.areAnimationsEnabled)
    }

    func search() -> DrawbridgeSearch? {
        guard let finder, let indexer else { return nil }
        excerpts.root = finder.root
        let note = notePage
        return DrawbridgeSearch(root: finder.root, place: place, index: indexer.index, usage: usage, pins: pins, shortcuts: .shared,
                                commands: { [weak self] in self.map(CommandList.available) ?? [] }, current: shown.flatMap(path),
                                headings: { note.map { NoteFacts(Array($0.text.text.utf16)).headings } ?? [] },
                                excerpts: excerpts, text: { [weak self] in self?.text(of: $0) },
                                rows: { indexer.index.notes.map { DataRow($0.key, $0.value.facts, $0.value.fingerprint) } })
    }

    // MARK: Leaving the screen

    /// The phone may end the app at any time after this, so everything is written first.
    func leaving() {
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        let end = { if task != .invalid { app.endBackgroundTask(task); task = .invalid } }
        task = app.beginBackgroundTask(expirationHandler: end)
        settle(end)
    }

    /// Saves every page, then does something once nothing is left to write.
    func settle(_ then: @escaping () -> Void) {
        pages.values.forEach { $0.save() }
        NoteFile.queue.async { DispatchQueue.main.async(execute: then) }
    }

    func returned() { lookAgain() }
}
