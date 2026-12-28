import Foundation

func testLooseleaf() {
    let two = Looseleaf(count: 2, width: 1000), five = Looseleaf(count: 5, width: 1000)
    check(Looseleaf(count: 1, width: 1000).page == 1000 && Looseleaf(count: 1, width: 1000).most == 0, "one page fills the pane")
    check(two.page == 704 && two.most == 408 && two.x(0, 0) == 0 && two.x(1, 0) == 704, "two, side by side: \(two)")
    check((0..<5).map { five.x($0, 0) } == [0, 704, 904, 936, 968], "those past the right edge fold: \((0..<5).map { five.x($0, 0) })")
    check((0..<5).map { five.x($0, five.most) } == [0, 32, 64, 96, 296], "and at the left: \((0..<5).map { five.x($0, five.most) })")
    check(five.isOpen(0, 0) && five.isOpen(1, 0) && !five.isOpen(3, 0) && !five.isOpen(0, five.most) && five.isOpen(4, five.most), "which can be seen")
    for width in [300.0, 500, 1000, 1600, 3000] { for count in 1...30 {
        let pages = Looseleaf(count: count, width: width)
        for n in 0..<count { for from in [0, pages.most / 2, pages.most] {
            let offset = pages.revealing(n, from: from), left = pages.x(n, offset), right = n + 1 < count ? pages.x(n + 1, offset) : width
            check(right - left >= pages.page - 1.5, "\(count) in \(width): page \(n) shows from \(from): \(left) to \(right) of \(pages.page)")
        } }
        check((0..<count).allSatisfy { pages.x($0, pages.most / 3) >= 0 && pages.x($0, pages.most / 3) <= width - pages.spine + 0.01 }, "every spine is in the pane: \(count) in \(width)")
    } }
    check(five.gap(at: 5, 0) == 0 && five.gap(at: 30, 0) == 1 && five.gap(at: 300, 0) == nil && five.gap(at: 995, 0) == 5, "between them")
}
