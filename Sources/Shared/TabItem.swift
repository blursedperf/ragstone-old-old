import Foundation

/// What a tab shows. Two tabs of one pane never show the same thing.
enum TabItem: Hashable {
    case file(URL)
    /// The days, which are in many files.
    case planner

    var file: URL? { if case .file(let url) = self { url } else { nil } }
}
