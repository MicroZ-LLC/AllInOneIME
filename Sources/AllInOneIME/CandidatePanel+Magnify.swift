import AllInOneIMECore
import AppKit
import QuartzCore

struct MagnifiedParts: Equatable {
    var scale: CGFloat
    var primary: NSRect
    var baseline: CGFloat
    var keycap: NSRect?
    var description: NSRect?
    var descriptionText: String?
    var action: NSRect?
}

struct PlacedRow {
    var parts: MagnifiedParts
    var anchor: NSPoint
}

extension CandidateView {
    static var magnifyClock: () -> CFTimeInterval = { CACurrentMediaTime() }
    static var magnifyReducesMotion: () -> Bool = { CandidateView.reducesMotion }

    var magnifyFocus: CGFloat? {
        model.highlighted == nil ? nil : CGFloat(focus.position(at: Self.magnifyClock()))
    }

    var shownHighlight: Int? {
        magnifyFocus.map { min(max(Int($0.rounded()), 0), max(model.rows.count - 1, 0)) }
    }

    func magnifyScale(_ index: Int) -> CGFloat {
        guard let focus = magnifyFocus, rowLayouts.indices.contains(index), rowLayouts[index].parts != nil else { return 1 }
        return CGFloat(RowMagnification.scale(distance: Double(index) - Double(focus)))
    }

    func magnifiedParts(_ index: Int) -> MagnifiedParts? { placedRow(index)?.parts }

    var selectionFrame: NSRect? { magnifyFocus.flatMap(selectionFrame(at:)) }

    func selectionFrame(at focus: CGFloat) -> NSRect? {
        guard let highlighted = model.highlighted, rowLayouts.indices.contains(highlighted) else { return nil }
        let clamped = min(max(focus, 0), CGFloat(rowLayouts.count - 1))
        let lower = Int(clamped.rounded(.down)), upper = min(lower + 1, rowLayouts.count - 1)
        let from = rowLayouts[lower].frame, to = rowLayouts[upper].frame
        let along = clamped - CGFloat(lower)
        func mix(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * along }
        return NSRect(x: mix(from.minX, to.minX), y: mix(from.minY, to.minY), width: mix(from.width, to.width), height: mix(from.height, to.height))
    }

    private var showsMotion: Bool {
        window?.isVisible == true && (window?.alphaValue ?? 0) > 0 && !Self.magnifyReducesMotion()
    }

    func retargetFocus(from old: PanelModel) {
        guard let target = model.highlighted else { return }
        let sameList = old.rows == model.rows && old.horizontal == model.horizontal
        if sameList, old.highlighted == target { return }
        let now = Self.magnifyClock()
        focusShown = CGFloat(focus.position(at: now))
        if sameList, old.highlighted != nil, showsMotion {
            focus.move(to: Double(target), at: now)
            startFocusLink()
        } else {
            focus.jump(to: Double(target))
        }
    }

    private func startFocusLink() {
        guard focusLink == nil else { return }
        let link = displayLink(target: self, selector: #selector(focusStep))
        link.add(to: .main, forMode: .common)
        focusLink = link
    }

    @objc private func focusStep(_ link: CADisplayLink) {
        invalidateMagnified()
        guard !focus.isMoving(at: Self.magnifyClock()) else { return }
        link.invalidate()
        focusLink = nil
    }

    private func invalidateMagnified() {
        guard let now = magnifyFocus else { return }
        let before = focusShown ?? now
        focusShown = now
        var area = NSRect.null
        for index in rowLayouts.indices where abs(CGFloat(index) - before) < CGFloat(RowMagnification.reach)
            || abs(CGFloat(index) - now) < CGFloat(RowMagnification.reach) {
            area = area.union(rowLayouts[index].frame)
        }
        for focus in [before, now] { area = selectionFrame(at: focus).map(area.union) ?? area }
        setNeedsDisplay(area.isNull ? bounds : area.insetBy(dx: -2, dy: -4))
    }

    func placedRow(_ index: Int) -> PlacedRow? {
        guard rowLayouts.indices.contains(index), model.rows.indices.contains(index) else { return nil }
        let layout = rowLayouts[index], row = model.rows[index]
        let action = actionArea(layout, row)
        guard let parts = layout.parts else {
            let first = Self.line(of: primaryText(row, header: layout.header, selected: index == shownHighlight),
                                  font: Fonts.text(for: row.kind, selected: index == shownHighlight))
            let plain = MagnifiedParts(scale: 1, primary: layout.textFrame, baseline: layout.textFrame.minY + first.baseline,
                                       keycap: layout.labelFrame.isEmpty ? nil : layout.labelFrame, description: nil, descriptionText: nil,
                                       action: action)
            return PlacedRow(parts: plain, anchor: layout.textFrame.origin)
        }
        let scale = magnifyScale(index)
        let width = scale * (index == shownHighlight ? parts.selectedWidth : parts.regularWidth)
        let top = layout.textFrame.minY, baseline = top + parts.line.baseline
        var primary = NSRect(x: layout.textFrame.minX, y: baseline - scale * parts.line.baseline, width: width, height: scale * parts.line.height)
        var anchor = NSPoint(x: primary.minX, y: baseline), shownBaseline = baseline
        var descriptionX = primary.maxX + Metrics.descriptionGap
        if parts.centred {
            let centre = layout.textFrame.minX + parts.reserved / 2, middle = top + parts.line.height / 2
            anchor = NSPoint(x: centre, y: middle)
            primary = NSRect(x: centre - width / 2, y: middle - scale * parts.line.height / 2, width: width, height: scale * parts.line.height)
            shownBaseline = middle + scale * (parts.line.baseline - parts.line.height / 2)
            descriptionX = layout.textFrame.minX + parts.reserved + Metrics.descriptionGap
        }
        let description = parts.description.map { _ in
            NSRect(x: descriptionX, y: baseline - parts.descriptionLine.baseline, width: parts.descriptionWidth, height: parts.descriptionLine.height)
        }
        let keycap = layout.labelFrame.isEmpty || layout.header ? nil : Self.scaled(layout.labelFrame, by: scale)
        let shown = MagnifiedParts(scale: scale, primary: primary, baseline: shownBaseline, keycap: keycap, description: description,
                                   descriptionText: parts.description, action: action)
        return PlacedRow(parts: shown, anchor: anchor)
    }

    private func actionArea(_ layout: RowLayout, _ row: PanelModel.Row) -> NSRect? {
        let width = trailingWidth(row, header: layout.header)
        guard !model.horizontal, width > 0 else { return nil }
        let height = row.tag != nil && !layout.header ? Metrics.tagHeight : Metrics.smallKeycapHeight
        return NSRect(x: layout.frame.maxX - Metrics.rowInsetX - width, y: (layout.lineMidY - height / 2).rounded(), width: width, height: height)
    }

    static func scaled(_ frame: NSRect, by scale: CGFloat) -> NSRect {
        NSRect(x: frame.midX - frame.width * scale / 2, y: frame.midY - frame.height * scale / 2,
               width: frame.width * scale, height: frame.height * scale)
    }

    static func scaling(_ scale: CGFloat, about point: NSPoint, _ body: () -> Void) {
        guard scale != 1 else { return body() }
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: point.x, yBy: point.y)
        transform.scaleX(by: scale, yBy: scale)
        transform.translateX(by: -point.x, yBy: -point.y)
        transform.concat()
        body()
        NSGraphicsContext.restoreGraphicsState()
    }
}
