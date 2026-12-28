import AppKit

/// What an empty tab shows: a prompt to choose a folder, or a hint about opening files.
final class PlaceholderView: NSStackView {
    private let title = NSTextField(labelWithString: "")
    private let detail = NSTextField(wrappingLabelWithString: "")
    private let choose = NSButton(title: "Choose Folder…", target: nil, action: #selector(MainWindowController.chooseFolder(_:)))

    init() {
        super.init(frame: .zero)
        title.font = .systemFont(ofSize: 20, weight: .semibold)
        detail.textColor = .secondaryLabelColor
        detail.alignment = .center
        detail.preferredMaxLayoutWidth = 340
        choose.bezelStyle = .rounded
        choose.controlSize = .large
        choose.keyEquivalent = "\r"
        orientation = .vertical
        spacing = 10
        setViews([title, detail, choose], in: .center)
        setCustomSpacing(18, after: detail)
    }

    required init?(coder: NSCoder) { nil }

    func apply(_ theme: Theme) {
        title.textColor = theme.color(.text)
        detail.textColor = theme.color(.secondary)
    }

    func show(hasFolder: Bool) {
        title.stringValue = hasFolder ? "Nothing open" : "Choose a folder to work on"
        detail.stringValue = hasFolder
            ? "Press ⌘J for the Drawbridge, to find a file or anything else, or ⌘N to make a note."
            : "Ragstone can read and change only the folder you choose. It has no network access."
        choose.isHidden = hasFolder
    }
}
