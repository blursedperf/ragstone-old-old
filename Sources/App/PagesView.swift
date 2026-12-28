import AppKit

/// Holds what a pane's tabs show: the chosen one alone, or all of them side by side as loose pages.
final class PagesView: NSView {
    var onSelect: (Int) -> Void = { _ in }
    var onClose: (Int) -> Void = { _ in }
    var onCarry: (Int, NSPoint?) -> Void = { _, _ in }
    var onRelease: (Int, NSPoint) -> Void = { _, _ in }
    var makeMenu: (Int) -> NSMenu? = { _ in nil }
    /// These pages can be seen now.
    var onShow: ([Int]) -> Void = { _ in }

    private(set) var isLooseleaf = false
    private(set) var offset = 0.0
    private(set) var spines: [SpineView] = []
    private var pages: [NSView] = []
    private var labels: [TabLabel] = []
    private var selected = 0
    var isInUse = true { didSet { if isInUse != oldValue { showSpines() } } }
    private let scroller = NSScroller(frame: NSRect(x: 0, y: 0, width: 100, height: 14))
    private var slide: (from: Double, to: Double, start: CFTimeInterval)?
    private var link: CADisplayLink?
    private var waiting: Timer?

    override init(frame: NSRect) {
        super.init(frame: frame)
        clipsToBounds = true
        scroller.scrollerStyle = .overlay
        scroller.target = self
        scroller.action = #selector(scrolled)
        scroller.isHidden = true
        addSubview(scroller)
    }

    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }

    var places: Looseleaf { Looseleaf(count: pages.count, width: bounds.width) }

    /// The views are those of the tabs, in order.
    func show(_ pages: [NSView], _ labels: [TabLabel], selected: Int, isLooseleaf: Bool) {
        let isNew = isLooseleaf != self.isLooseleaf || pages != self.pages || selected != self.selected
        (self.pages, self.labels, self.selected, self.isLooseleaf) = (pages, labels, selected, isLooseleaf)
        for page in pages where page.superview !== self {
            page.autoresizingMask = []
            addSubview(page)
        }
        let wanted = isLooseleaf ? pages.count : 0
        while spines.count > wanted { spines.removeLast().removeFromSuperview() }
        while spines.count < wanted { spines.append(makeSpine(spines.count)) }
        showSpines()
        for (n, page) in pages.enumerated() { page.isHidden = !isLooseleaf && n != selected }
        if isLooseleaf { putInOrder() }
        arrange()
        if isLooseleaf, isNew { reveal() }
    }

    private func makeSpine(_ n: Int) -> SpineView {
        let spine = SpineView()
        spine.onSelect = { [weak self] in self?.onSelect(n) }
        spine.onClose = { [weak self] in self?.onClose(n) }
        spine.onCarry = { [weak self] in self?.onCarry(n, $0) }
        spine.onRelease = { [weak self] in self?.onRelease(n, $0) }
        spine.makeMenu = { [weak self] in self?.makeMenu(n) }
        addSubview(spine)
        return spine
    }

    private func showSpines() { for (n, spine) in spines.enumerated() where labels.indices.contains(n) { spine.show(labels[n], isSelected: n == selected, isInUse: isInUse) } }

    /// Each page lies over the one before it. Sorting leaves the keyboard where it is, which adding them again would not.
    private func putInOrder() {
        var order: [ObjectIdentifier: Int] = [ObjectIdentifier(scroller): .max]
        for (n, page) in pages.enumerated() { order[ObjectIdentifier(page)] = 2 * n }
        for (n, spine) in spines.enumerated() { order[ObjectIdentifier(spine)] = 2 * n + 1 }
        withUnsafeMutablePointer(to: &order) { pointer in
            sortSubviews({ a, b, context in
                let order = context!.assumingMemoryBound(to: [ObjectIdentifier: Int].self).pointee
                let (a, b) = (order[ObjectIdentifier(a)] ?? -1, order[ObjectIdentifier(b)] ?? -1)
                return a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame
            }, context: pointer)
        }
    }

    // MARK: Placing

    override func resizeSubviews(withOldSize old: NSSize) {
        // The chosen page stays in view.
        if isLooseleaf, old.width != bounds.width {
            stopSliding()
            offset = places.revealing(selected, from: offset)
        }
        arrange()
    }

    private func arrange() {
        guard isLooseleaf else {
            scroller.isHidden = true
            for page in pages where page.frame != bounds { page.frame = bounds }
            return
        }
        let places = places
        offset = min(max(offset, 0), places.most)
        for (n, page) in pages.enumerated() {
            let x = places.x(n, offset).rounded()
            spines[n].frame = NSRect(x: x, y: 0, width: places.spine, height: bounds.height)
            spines[n].isBesideSpine = n > 0 && spines[n - 1].frame.maxX >= x
            let frame = NSRect(x: x + places.spine, y: 0, width: places.page - places.spine, height: bounds.height)
            if page.frame != frame { page.frame = frame }
        }
        scroller.isHidden = places.most == 0
        scroller.frame = NSRect(x: 0, y: bounds.height - 14, width: bounds.width, height: 14)
        scroller.knobProportion = bounds.width / max(bounds.width + places.most, 1)
        scroller.doubleValue = places.most > 0 ? offset / places.most : 0
        scroller.isEnabled = places.most > 0
        onShow(pages.indices.filter { places.isOpen($0, offset) })
    }

    // MARK: Scrolling

    /// Slides the chosen page into view. During a click that waits, so that the text does not move under the pointer.
    func reveal() {
        waiting?.invalidate()
        guard NSEvent.pressedMouseButtons == 0 else {
            // This does not fire while a view is following the mouse.
            waiting = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: false) { [weak self] _ in self?.reveal() }
            return
        }
        waiting = nil
        guard isLooseleaf else { return }
        let to = places.revealing(selected, from: offset)
        guard to != offset else { return stopSliding() }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || window?.isVisible != true {
            stopSliding()
            offset = to
            return arrange()
        }
        slide = (offset, to, CACurrentMediaTime())
        if link == nil {
            link = displayLink(target: self, selector: #selector(slideOn))
            link?.add(to: .main, forMode: .common)
        }
    }

    @objc private func slideOn() {
        guard let slide else { return stopSliding() }
        let t = min(1, (CACurrentMediaTime() - slide.start) / 0.2), eased = 1 - pow(1 - t, 3)
        offset = slide.from + (slide.to - slide.from) * eased
        arrange()
        if t == 1 { stopSliding() }
    }

    private func stopSliding() {
        slide = nil
        link?.invalidate()
        link = nil
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stopSliding() }
    }

    func scroll(to new: Double) {
        stopSliding()
        offset = new
        arrange()
    }

    @objc private func scrolled() { scroll(to: scroller.doubleValue * places.most) }

    /// Pages scroll up and down themselves, and hand on what goes sideways.
    override func wantsForwardedScrollEvents(for axis: NSEvent.GestureAxis) -> Bool { isLooseleaf && axis == .horizontal }

    override func scrollWheel(with event: NSEvent) {
        guard isLooseleaf, event.scrollingDeltaX != 0 else { return super.scrollWheel(with: event) }
        scroll(to: offset - event.scrollingDeltaX)
    }

    // MARK: Dropping

    /// Which place a tab dropped on a spine would take, and where to mark it.
    func gap(at point: NSPoint) -> (index: Int, x: CGFloat)? {
        guard isLooseleaf, bounds.contains(point), let n = places.gap(at: point.x, offset) else { return nil }
        // Past the last spine of those folded together, the next page is further on.
        let isAfter = n > 0 && point.x < places.x(n - 1, offset) + places.spine && point.x >= places.x(n - 1, offset)
        return (n, isAfter ? places.x(n - 1, offset) + places.spine : places.x(n, offset))
    }
}
