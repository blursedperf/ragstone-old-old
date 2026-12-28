import Foundation

/// What a tab says.
struct TabLabel: Equatable {
    var title: String
    var symbol: String
    var tip: String

    static func labels(for items: [TabItem?], root: URL?) -> [TabLabel] {
        let titles = items.map { $0?.file.map { FileNode(url: $0, isFolder: false).title } }
        return zip(items, titles).map { item, title in
            if item == .planner { return TabLabel(title: "Planner", symbol: "calendar", tip: "What is planned, by day") }
            guard let file = item?.file, let title else { return TabLabel(title: "New Tab", symbol: "square.dashed", tip: "Empty tab") }
            // Two files with one name are told apart by their folders.
            let isShared = titles.filter { $0 == title }.count > 1
            let folder = file.deletingLastPathComponent().lastPathComponent
            let path = root.map { String(file.path.dropFirst($0.path.count + 1)) } ?? file.lastPathComponent
            return TabLabel(title: isShared ? "\(title) – \(folder)" : title, symbol: FileKind(file).symbol, tip: path)
        }
    }
}

extension Optional where Wrapped == FileKind {
    /// The SF Symbol for a kind of file. Nil is a folder.
    var symbol: String {
        switch self {
        case nil: "folder"
        case .note: "doc.text"
        case .pdf: "doc.richtext"
        case .audio: "waveform"
        case .video: "film"
        case .database: "tablecells"
        }
    }
}
