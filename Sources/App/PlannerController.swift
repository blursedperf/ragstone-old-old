import AppKit

/// The planner: a day, a week or a month, drawn from the notes. What is changed here is written straight to them.
final class PlannerController: NSViewController {
    enum Mode: String, CaseIterable {
        case day, week, month
        var title: String { rawValue.capitalized }

        private static let key = "plannerMode"
        static var saved: Mode {
            get { Session.defaults.string(forKey: key).flatMap(Mode.init) ?? .day }
            set { Session.defaults.set(newValue.rawValue, forKey: key) }
        }
    }

    /// Everything that is drawn, to tell when it has changed.
    private struct Shown: Equatable { var mode: Mode; var day, today: Day; var days: [DaySummary]; var calendar: MiniCalendar.Month? }

    weak var host: PlannerHost?
    private(set) var day = Day.today()
    private(set) var mode = Mode.saved
    var hours: PlanHours { PlannerSettings.hours }
    /// The time the next block will have.
    private(set) var draft = TimeRange(9 * 60)
    /// Whether that was chosen on the hours.
    private(set) var isPicked = false
    /// Where the arrows are on the hours.
    var hour = 9
    /// The day the arrows are on in the small calendar, which shows its month.
    private(set) var cursor = Day.today()

    private(set) lazy var bar = PlannerBar(self)
    private(set) var page: PlannerPage?
    let scroll = PlannerScrollView()
    private var shown: Shown?
    private var fields: [String: PlannerField] = [:]
    /// What gets the keyboard once it is drawn, which may be after the index has caught up.
    var pending: String?
    /// The mouse is being followed, so the page must stay as it is.
    var isHeld = false
    private var isStale = false
    private var clock: Timer?
    /// While something is dragged: what shows it, and the button it is held over.
    let carried = PlannerCarried()
    var turn: (step: Int, at: Date)?

    /// Has the keyboard when nothing in the planner does.
    var stop: NSView { view }

    override func loadView() {
        let root = PlannerView(frame: NSRect(x: 0, y: 0, width: 760, height: 640))
        root.onKey = { [weak self] in self?.handle($0) ?? false }
        root.onLayout = { [weak self] in self?.arrange() }
        root.onShow = { [weak self] in self?.refresh() }
        scroll.hasVerticalScroller = true
        scroll.automaticallyAdjustsContentInsets = false
        root.addSubview(bar)
        root.addSubview(scroll)
        view = root
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: ThemeStore.changed, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(themeChanged), name: PlannerSettings.changed, object: nil)
        clock = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            if self.shown?.today != .today() { self.refresh() }
            (self.page as? DayPage)?.hours.updateNow()
        }
        themeChanged()
    }

    @objc private func themeChanged() {
        scroll.backgroundColor = Theme.current.color(.background)
        view.needsDisplay = true
        shown = nil
        refresh()
    }

    // MARK: What is shown

    func go(to day: Day, _ mode: Mode) {
        if day != self.day { isPicked = false }
        if mode != self.mode { Mode.saved = mode }
        (self.day, self.mode, cursor) = (day, mode, day)
        refresh(evenIfHeld: true)
    }

    func show(_ mode: Mode) { go(to: day, mode) }
    func goToToday() { go(to: .today(), mode) }
    func step(_ step: Int) { go(to: mode == .month ? day.firstOfMonth(after: step) : day + step * (mode == .day ? 1 : 7), mode) }

    /// Moves about in the small calendar, without leaving the day.
    func look(at day: Day) {
        cursor = day
        refresh()
    }

    /// Reads the notes again, and draws the page afresh if anything is different.
    func refresh(evenIfHeld: Bool = false) {
        let isTyping = (view.window?.firstResponder as? NSTextView)?.hasMarkedText() == true && focused != nil
        guard !view.isHiddenOrHasHiddenAncestor, !isTyping, !isHeld || evenIfHeld, let book = host?.dayBook else { return isStale = true }
        isStale = false
        let today = Day.today(), first = PlannerSettings.firstWeekday
        let days = switch mode { case .day: [day]; case .week: day.week(startingOn: first); case .month: day.month(startingOn: first) }
        let calendar = mode == .day ? MiniCalendar.Month(days: cursor.month(startingOn: first), cursor: cursor, notes: Set(book.notes.keys), busy: book.busy()) : nil
        let new = Shown(mode: mode, day: day, today: today, days: days.map { book.summary($0, today: today) }, calendar: calendar)
        guard new != shown else { return restoreFocus(nil) }
        let old = shown
        shown = new
        draw(new, book, isSamePlace: old?.mode == new.mode && old?.days.first?.day == days.first)
    }

    /// After following the mouse.
    func release() {
        isHeld = false
        if isStale { refresh() }
    }

    private func draw(_ new: Shown, _ book: DayBook, isSamePlace: Bool) {
        let held = focused, key = held?.key, selection = (held as? PlannerField)?.currentEditor()?.selectedRange
        // What has been typed and not yet added stays.
        var typed = fields.mapValues(\.stringValue)
        for time in ["start", "end"] where key != time { typed[time] = nil }
        let place = scroll.contentView.bounds.origin
        fields = [:]
        let page: PlannerPage = switch new.mode {
        case .day: DayPage(new.days[0], new.calendar, self)
        case .week: WeekPage(new.days, self)
        case .month: MonthPage(new.days, self)
        }
        for (key, text) in typed where !text.isEmpty { fields[key]?.stringValue = text }
        self.page = page
        scroll.documentView = page
        let isNear = abs(new.day - new.today) < 2 && new.mode == .day
        let title = switch new.mode {
        case .day: new.day.fullName
        case .week: "\(new.days[0].day.shortName) – \(new.days[6].day.name)"
        case .month: new.day.monthName
        }
        bar.show(title, isNear ? new.day.name(from: new.today) : "", mode: new.mode, hasNote: book.hasNote(new.day))
        arrange()
        if isSamePlace { page.scroll(place) } else { page.scroll(.zero) }
        restoreFocus(key, selection)
    }

    private func restoreFocus(_ key: String?, _ selection: NSRange? = nil) {
        guard let window = view.window else { return }
        // Not if the keyboard has gone elsewhere, such as to the Drawbridge.
        let holder = window.firstResponder as? NSView
        guard key != nil || holder === view || focused != nil else { return pending = nil }
        let stops = stops
        if let pending, let stop = stops.first(where: { $0.key == pending }) {
            self.pending = nil
            return focus(stop)
        }
        guard let key else { return }
        guard let stop = stops.first(where: { $0.key == key }) else { return _ = window.makeFirstResponder(view) }
        focus(stop)
        if let selection, let field = stop as? PlannerField { field.currentEditor()?.selectedRange = NSIntersectionRange(selection, NSRange(location: 0, length: field.stringValue.utf16.count)) }
    }

    private func arrange() {
        let size = view.bounds.size
        bar.frame = NSRect(x: 0, y: 0, width: size.width, height: PlannerBar.height)
        scroll.frame = NSRect(x: 0, y: PlannerBar.height, width: size.width, height: max(0, size.height - PlannerBar.height))
        guard let page, size.width > 80 else { return }
        let width = scroll.contentSize.width, height = page.fit(width)
        page.setFrameSize(NSSize(width: width, height: max(height, scroll.contentSize.height)))
    }

    // MARK: Fields

    /// A field that is emptied when what is in it is added.
    func field(_ key: String, _ hint: String, _ text: String = "", label: String, add: @escaping (String) -> Void) -> PlannerField {
        keep(PlannerField(key, hint, text, label: label) { field in
            let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            field.stringValue = ""
            add(text)
        })
    }

    private func keep(_ field: PlannerField) -> PlannerField {
        field.onLeave = { [weak self, weak field] command in field.flatMap { self?.leave($0, command) } ?? false }
        fields[field.key] = field
        return field
    }

    /// For adding a block at a time.
    func blockForm() -> PlannerRow {
        let submit = { [weak self] (_: PlannerField) in self?.addBlock() ?? () }
        let start = keep(PlannerField("start", "", "", label: "Start time", done: submit)), end = keep(PlannerField("end", "", "", label: "End time", done: submit))
        let title = keep(PlannerField("title:" + day.text, "Add a time block…", label: "Time block", done: submit))
        let button = PlannerButton("title:button", "Add") { [weak self] in self?.addBlock() }
        showDraft()
        return PlannerRow([(PlannerFieldBox(start), 50), (PlannerText("–"), 8), (PlannerFieldBox(end), 50), (PlannerFieldBox(title), nil), (button, button.width)], height: 26)
    }

    private func showDraft() {
        fields["start"]?.stringValue = String(draft.text.prefix(5))
        fields["end"]?.stringValue = String(draft.text.suffix(5))
    }

    /// A time was chosen on the hours. All it needs now is a title.
    func choose(_ time: TimeRange, isDrawn: Bool) {
        (draft, isPicked, hour) = (time, !isDrawn, time.start / 60)
        showDraft()
        page?.needsDisplay = true
        (page as? DayPage)?.hours.needsDisplay = true
        if let title = fields["title:" + day.text] { focus(title) }
    }

    private func addBlock() {
        guard let title = fields["title:" + day.text], let start = fields["start"], let end = fields["end"] else { return }
        let text = title.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return focus(title) }
        guard let from = TimeRange.minutes(start.stringValue, isTyped: true) else { NSSound.beep(); return focus(start) }
        guard let to = TimeRange.minutes(end.stringValue, isTyped: true) else { NSSound.beep(); return focus(end) }
        let time = TimeRange(from, to)
        title.stringValue = ""
        if time.end < TimeRange.last { draft = TimeRange(time.end) }
        isPicked = false
        showDraft()
        host?.add(text, at: time, on: day)
    }
}

/// Holds the planner. Takes the keyboard itself when nothing in it has it.
final class PlannerView: NSView {
    var onKey: (NSEvent) -> Bool = { _ in false }
    var onLayout: () -> Void = {}
    var onShow: () -> Void = {}
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) { if !onKey(event) { super.keyDown(with: event) } }
    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(self) }
    override func viewDidUnhide() { super.viewDidUnhide(); onShow() }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if window != nil { onShow() } }

    override func layout() {
        super.layout()
        onLayout()
    }

    override func draw(_ dirtyRect: NSRect) {
        Theme.current.color(.background).setFill()
        bounds.fill()
    }
}

/// Leaves the arrow keys to the planner.
final class PlannerScrollView: NSScrollView {
    override func keyDown(with event: NSEvent) { nextResponder?.keyDown(with: event) }
}
