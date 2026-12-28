import PDFKit

enum MarkupTool: Int, CaseIterable {
    case select, highlight, underline, strikeOut, draw, note, erase

    var label: (symbol: String, name: String) {
        switch self {
        case .select: ("cursorarrow", "Select")
        case .highlight: ("highlighter", "Highlight text")
        case .underline: ("underline", "Underline text")
        case .strikeOut: ("strikethrough", "Strike through text")
        case .draw: ("pencil.tip", "Draw")
        case .note: ("note.text", "Add a note")
        case .erase: ("eraser", "Erase markup")
        }
    }
}

/// A PDF view that turns selections and mouse movements into markup.
final class MarkupPDFView: SafePDFView {
    static let markupTypes: Set<String> = ["Highlight", "Underline", "StrikeOut", "Ink", "Text"]

    var tool = MarkupTool.select { didSet { markSelection() } }
    var color = NSColor.systemYellow
    var canMarkUp = false
    var onAdd: ([(PDFAnnotation, PDFPage)]) -> Void = { _ in }
    var onErase: (PDFAnnotation, PDFPage) -> Void = { _, _ in }
    var onNote: (PDFAnnotation?, PDFPage, NSPoint) -> Void = { _, _, _ in }

    private var stroke: (page: PDFPage, points: [NSPoint])?
    private let preview = CAShapeLayer()

    override func keyDown(with event: NSEvent) {
        if event.plainKey, event.specialKey == .upArrow, isAtTop, leaveUpwards() { return }
        super.keyDown(with: event)
    }

    private var isAtTop: Bool {
        guard let page = documentView, let clip = page.enclosingScrollView?.contentView else { return true }
        return page.isFlipped ? clip.bounds.minY <= page.frame.minY + 1 : clip.bounds.maxY >= page.frame.maxY - 1
    }

    override func mouseDown(with event: NSEvent) {
        guard canMarkUp, let (page, point) = location(event) else { return super.mouseDown(with: event) }
        let hit = page.annotations.last { Self.markupTypes.contains($0.type ?? "") && $0.bounds.insetBy(dx: -3, dy: -3).contains(point) }
        switch tool {
        case .draw:
            stroke = (page, [point])
        case .erase:
            if let hit { onErase(hit, page) }
        case .note:
            onNote(hit?.type == "Text" ? hit : nil, page, point)
        default:
            if hit?.type == "Text" { return onNote(hit, page, point) }
            super.mouseDown(with: event)
            // PDFKit may have followed the whole drag already.
            if NSEvent.pressedMouseButtons & 1 == 0 { markSelection() }
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard var s = stroke else {
            if tool != .erase, tool != .note { super.mouseDragged(with: event) }
            return
        }
        s.points.append(convert(convert(event.locationInWindow, from: nil), to: s.page))
        stroke = s
        showPreview()
    }

    override func mouseUp(with event: NSEvent) {
        guard let s = stroke else {
            super.mouseUp(with: event)
            return markSelection()
        }
        stroke = nil
        preview.removeFromSuperlayer()
        if let ink = Self.ink(s.points, color) { onAdd([(ink, s.page)]) }
    }

    /// Applies the chosen text tool to the selected text.
    func markSelection() {
        let type: PDFAnnotationSubtype
        switch tool {
        case .highlight: type = .highlight
        case .underline: type = .underline
        case .strikeOut: type = .strikeOut
        default: return
        }
        guard canMarkUp, let selection = currentSelection, selection.string?.isEmpty == false else { return }
        var added: [(PDFAnnotation, PDFPage)] = []
        for line in selection.selectionsByLine() {
            for page in line.pages {
                let bounds = line.bounds(for: page)
                guard bounds.width > 0.5, bounds.height > 0.5 else { continue }
                let a = PDFAnnotation(bounds: bounds, forType: type, withProperties: nil)
                a.color = type == .highlight ? color.withAlphaComponent(0.5) : color
                added.append((a, page))
            }
        }
        clearSelection()
        if !added.isEmpty { onAdd(added) }
    }

    static func ink(_ points: [NSPoint], _ color: NSColor) -> PDFAnnotation? {
        guard points.count > 1 else { return nil }
        let path = NSBezierPath()
        path.move(to: points[0])
        for p in points.dropFirst() { path.line(to: p) }
        let bounds = path.bounds.insetBy(dx: -3, dy: -3)
        // An ink path is measured from the corner of its annotation.
        path.transform(using: AffineTransform(translationByX: -bounds.minX, byY: -bounds.minY))
        let a = PDFAnnotation(bounds: bounds, forType: .ink, withProperties: nil)
        let border = PDFBorder()
        border.lineWidth = 2
        a.border = border
        a.color = color
        a.add(path)
        return a
    }

    private func showPreview() {
        guard let s = stroke else { return }
        wantsLayer = true
        let path = CGMutablePath()
        path.addLines(between: s.points.map { convert($0, from: s.page) })
        preview.path = path
        preview.strokeColor = color.cgColor
        preview.fillColor = nil
        preview.lineWidth = 2 * scaleFactor
        preview.lineCap = .round
        preview.zPosition = 1_000
        if preview.superlayer == nil { layer?.addSublayer(preview) }
    }
}
