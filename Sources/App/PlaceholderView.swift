import AppKit

/// What an empty tab shows: a prompt to choose a folder, or things to open and make.
final class PlaceholderView: NSStackView {
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(wrappingLabelWithString: "")
    let list = NewTabList()
    private let choose = PlannerButton("choose", "Choose Folder…", .prominent) { NSApp.sendAction(#selector(MainWindowController.chooseFolder(_:)), to: nil, from: nil) }

    init() {
        super.init(frame: .zero)
        title.font = .systemFont(ofSize: 20, weight: .semibold)
        detail.alignment = .center
        detail.preferredMaxLayoutWidth = 340
        choose.pad = 16
        choose.keyEquivalent = "\r"
        orientation = .vertical
        spacing = 10
        setViews([title, detail, choose, list], in: .center)
        setCustomSpacing(18, after: detail)
    }

    required init?(coder: NSCoder) { nil }

    func apply(_ theme: Theme) {
        title.textColor = theme.color(.text)
        detail.textColor = theme.color(.secondary)
        choose.needsDisplay = true
        list.needsDisplay = true
    }

    func show(hasFolder: Bool) {
        title.stringValue = "Choose a folder to work on"
        detail.stringValue = "Ragstone can read and change only the folders you open as Coffers. It has no network access."
        for view in [title, detail, choose] { view.isHidden = hasFolder }
        list.isHidden = !hasFolder
        list.reset()
    }
}
