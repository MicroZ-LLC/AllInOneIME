import AllInOneIMECore
import AppKit
import QuartzCore

struct MagnifiedParts: Equatable {
    var scale: CGFloat
    var primary: NSRect
    var baseline: CGFloat
    var keycap: NSRect?
    var icon: NSRect?
    var description: NSRect?
    var descriptionText: String?
    var action: NSRect?
    var secondLine: NSRect? = nil
}

struct RowGrowth: Equatable {
    var rest: NSRect
    var grown: NSRect
    var scale: CGFloat

    private var leadingAnchor: (rest: NSPoint, grown: NSPoint) {
        (NSPoint(x: rest.minX, y: rest.midY), NSPoint(x: grown.minX, y: rest.midY))
    }

    private var trailingAnchor: (rest: NSPoint, grown: NSPoint) {
        (NSPoint(x: rest.maxX, y: rest.midY), NSPoint(x: grown.maxX, y: rest.midY))
    }

    func leading(_ rect: NSRect) -> NSRect { mapped(rect, leadingAnchor) }

    func trailing(_ rect: NSRect) -> NSRect { mapped(rect, trailingAnchor) }

    func shown(_ parts: MagnifiedParts) -> MagnifiedParts {
        var shown = parts
        shown.scale = scale
        shown.primary = leading(parts.primary)
        shown.baseline = leading(NSRect(x: parts.primary.minX, y: parts.baseline, width: 0, height: 0)).minY
        shown.keycap = parts.keycap.map(leading)
        shown.icon = parts.icon.map(leading)
        shown.description = parts.description.map(leading)
        shown.secondLine = parts.secondLine.map(leading)
        shown.action = parts.action.map(trailing)
        return shown
    }

    @MainActor func drawLeading(_ body: () -> Void) {
        CandidateView.scaling(scale, from: leadingAnchor.rest, to: leadingAnchor.grown, body)
    }

    @MainActor func drawTrailing(_ body: () -> Void) {
        CandidateView.scaling(scale, from: trailingAnchor.rest, to: trailingAnchor.grown, body)
    }

    private func mapped(_ rect: NSRect, _ anchor: (rest: NSPoint, grown: NSPoint)) -> NSRect {
        guard scale != 1 else { return rect }
        return NSRect(
            x: anchor.grown.x + scale * (rect.minX - anchor.rest.x), y: anchor.grown.y + scale * (rect.minY - anchor.rest.y),
            width: scale * rect.width, height: scale * rect.height)
    }
}

struct MagnifyFocus {
    var animation = FocusAnimation(at: 0)
    var shown: CGFloat?

    func position(at time: CFTimeInterval) -> CGFloat { CGFloat(animation.position(at: time)) }

    func isMoving(at time: CFTimeInterval) -> Bool { animation.isMoving(at: time) }

    mutating func retarget(to target: Int, from previous: Int?, sameList: Bool, animated: Bool, at time: CFTimeInterval) -> Bool {
        if sameList, previous == target { return false }
        shown = position(at: time)
        guard sameList, previous != nil, animated else {
            animation.jump(to: Double(target))
            return false
        }
        animation.move(to: Double(target), at: time)
        return true
    }

    mutating func advance(at time: CFTimeInterval) -> (before: CGFloat, now: CGFloat) {
        let now = position(at: time)
        defer { shown = now }
        return (shown ?? now, now)
    }

    static func affected(_ frames: [NSRect], _ span: (before: CGFloat, now: CGFloat)) -> NSRect {
        let reach = CGFloat(RowMagnification.reach)
        var area = NSRect.null
        for (index, frame) in frames.enumerated() where abs(CGFloat(index) - span.before) < reach || abs(CGFloat(index) - span.now) < reach
        {
            area = area.union(frame)
        }
        return area
    }
}

extension CandidateView {
    static var magnifyClock: () -> CFTimeInterval = { CACurrentMediaTime() }
    static var magnifyReducesMotion: () -> Bool = { CandidateView.reducesMotion }

    var magnifyFocus: CGFloat? {
        model.highlighted == nil ? nil : rowMotion.position(at: Self.magnifyClock())
    }

    static func magnification(of index: Int, at focus: CGFloat?) -> CGFloat {
        guard let focus else { return 1 }
        return CGFloat(RowMagnification.scale(distance: Double(index) - Double(focus)))
    }

    static let peakScale = CGFloat(RowMagnification.peak)

    func magnifies(_ index: Int) -> Bool {
        rowLayouts.indices.contains(index) && rowLayouts[index].parts != nil && !rowLayouts[index].header
    }

    func magnifyScale(_ index: Int) -> CGFloat {
        guard magnifies(index), let focus = magnifyFocus else { return 1 }
        let line = model.line.flatMap { model.lines.indices.contains($0) ? model.lines[$0] : nil }
        return CGFloat(RowMagnification.scale(index: index, highlighted: Double(focus), line: line))
    }

    static func restCell(_ slot: NSRect) -> NSRect {
        NSRect(x: slot.minX + Metrics.magnifyOutset, y: slot.minY, width: slot.width / peakScale, height: slot.height)
    }

    func rowGrowth(_ index: Int, scale: CGFloat) -> RowGrowth {
        let layout = rowLayouts[index]
        let rest = model.horizontal && layout.parts != nil ? Self.restCell(layout.frame) : layout.frame
        let outset = Metrics.magnifyOutset * (scale - 1) / (Self.peakScale - 1)
        var grown = rest.insetBy(dx: -outset, dy: -(scale - 1) * rest.height / 2)
        if model.horizontal { grown.size.width = scale * rest.width }
        return RowGrowth(rest: rest, grown: grown, scale: scale)
    }

    func growth(_ index: Int) -> RowGrowth { rowGrowth(index, scale: magnifyScale(index)) }

    func shownArea(_ index: Int) -> NSRect {
        let area = drawnFrame(rowLayouts[index])
        return magnifies(index) ? area.union(rowGrowth(index, scale: Self.peakScale).grown) : area
    }

    func magnifiedParts(_ index: Int) -> MagnifiedParts? { restParts(index).map { growth(index).shown($0) } }

    var selectionFrame: NSRect? {
        guard let highlighted = model.highlighted, rowLayouts.indices.contains(highlighted) else { return nil }
        return growth(highlighted).grown
    }

    var magnifyClip: NSRect? {
        guard let clip = rowsClip else { return nil }
        guard let highlighted = model.highlighted, rowLayouts.indices.contains(highlighted) else { return clip }
        let overhang = max((growth(highlighted).grown.height - rowLayouts[highlighted].frame.height) / 2, 0)
        return clip.insetBy(dx: 0, dy: -overhang)
    }

    private func highlightShape(_ index: Int) -> (frame: NSRect, radius: CGFloat) {
        let growth = growth(index)
        return (growth.grown, model.horizontal ? growth.grown.height / 2 : Metrics.rowRadius * growth.scale)
    }

    func drawHighlights(dark: Bool) {
        drawPageRules()
        let selected = model.highlighted.flatMap { rowLayouts.indices.contains($0) ? highlightShape($0) : nil }
        if let index = hovered, index != model.highlighted, rowLayouts.indices.contains(index) {
            NSGraphicsContext.saveGraphicsState()
            if let selected {
                let outside = NSBezierPath(rect: bounds.insetBy(dx: -20, dy: -20))
                outside.appendRoundedRect(selected.frame, xRadius: selected.radius, yRadius: selected.radius)
                outside.windingRule = .evenOdd
                outside.addClip()
            }
            let hover = highlightShape(index)
            Self.hoverFill(dark: dark).setFill()
            NSBezierPath(roundedRect: hover.frame, xRadius: hover.radius, yRadius: hover.radius).fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        if let selected { drawSelection(selected.frame, radius: selected.radius) }
    }

    func row(at point: NSPoint, clicked: Bool = false) -> Int? {
        guard bounds.contains(point), !isOnSettings(point), magnifyClip?.contains(point) ?? true else { return nil }
        if let highlighted = model.highlighted, model.rows.indices.contains(highlighted), let frame = selectionFrame, frame.contains(point)
        {
            return CandidateLayout.row(at: point, frames: [frame], rows: [model.rows[highlighted]], clicked: clicked).map { _ in highlighted
            }
        }
        return CandidateLayout.row(at: point, frames: rowLayouts.map(\.frame), rows: model.rows, clicked: clicked)
    }

    func shownRowFrame(_ index: Int) -> NSRect? {
        guard let frame = rowFrame(index), !frame.isEmpty, rowsClip?.intersects(frame) ?? true else { return nil }
        return growth(index).grown
    }

    private var showsMotion: Bool {
        window?.isVisible == true && (window?.alphaValue ?? 0) > 0 && !Self.magnifyReducesMotion()
    }

    func retargetFocus(from old: PanelModel) {
        let time = Self.magnifyClock(), animated = showsMotion
        var moving = false
        if let target = model.highlighted {
            let sameList = old.rows == model.rows && old.horizontal == model.horizontal && old.line == model.line
            moving = rowMotion.retarget(to: target, from: old.highlighted, sameList: sameList, animated: animated, at: time)
        }
        if model.candidates != nil {
            let previous = old.candidates == nil ? nil : old.candidatesHighlighted
            moving =
                pillMotion.retarget(
                    to: model.candidatesHighlighted, from: previous, sameList: old.candidates == model.candidates,
                    animated: animated, at: time) || moving
        }
        if moving { startFocusLink() }
    }

    private func startFocusLink() {
        guard focusLink == nil else { return }
        let link = displayLink(target: self, selector: #selector(focusStep))
        link.add(to: .main, forMode: .common)
        focusLink = link
    }

    @objc private func focusStep(_ link: CADisplayLink) {
        let time = Self.magnifyClock()
        var area = NSRect.null
        if model.highlighted != nil {
            area = area.union(MagnifyFocus.affected(rowLayouts.indices.map(shownArea), rowMotion.advance(at: time)))
        }
        if model.candidates != nil {
            let shown = pills.indices.map { pills[$0].frame.union(pillGrown($0, scale: Self.peakScale)) }
            area = area.union(MagnifyFocus.affected(shown, pillMotion.advance(at: time)))
        }
        if !area.isNull { setNeedsDisplay(area.insetBy(dx: -2, dy: -2)) }
        guard !rowMotion.isMoving(at: time), !pillMotion.isMoving(at: time) else { return }
        link.invalidate()
        focusLink = nil
    }

    func restParts(_ index: Int) -> MagnifiedParts? {
        guard rowLayouts.indices.contains(index), model.rows.indices.contains(index) else { return nil }
        let layout = rowLayouts[index], row = model.rows[index], selected = index == model.highlighted
        let keycap = layout.labelFrame.isEmpty ? nil : layout.labelFrame
        let action = actionArea(layout, row)
        guard let parts = layout.parts else {
            let first = Self.line(
                of: primaryText(row, header: layout.header, selected: selected), font: Fonts.text(for: row.kind, selected: selected))
            return MagnifiedParts(
                scale: 1, primary: layout.textFrame, baseline: layout.textFrame.minY + first.baseline,
                keycap: keycap, icon: layout.iconFrame, description: nil, descriptionText: nil, action: action)
        }
        let left = layout.textFrame.minX, top = layout.textFrame.minY, baseline = top + parts.line.baseline
        let primary = NSRect(x: left, y: top, width: selected ? parts.selectedWidth : parts.regularWidth, height: parts.line.height)
        let description = parts.description.map { _ in
            NSRect(
                x: left + (parts.followsText ? ceil(primary.width) : parts.reserved) + parts.gap,
                y: baseline - parts.descriptionLine.baseline,
                width: parts.descriptionWidth, height: parts.descriptionLine.height)
        }
        let second =
            parts.secondHeight > 0
            ? NSRect(x: left, y: top + parts.secondOffset, width: parts.secondWidth, height: parts.secondHeight) : nil
        return MagnifiedParts(
            scale: 1, primary: primary, baseline: baseline, keycap: layout.header ? nil : keycap, icon: layout.iconFrame,
            description: description, descriptionText: parts.description, action: action, secondLine: second)
    }

    private func actionArea(_ layout: RowLayout, _ row: PanelModel.Row) -> NSRect? {
        let width = trailingWidth(row, header: layout.header)
        guard !model.horizontal, width > 0 else { return nil }
        let height = row.tag != nil && !layout.header ? Metrics.tagHeight : Metrics.smallKeycapHeight
        return NSRect(
            x: layout.frame.maxX - Metrics.rowInsetX - width, y: (layout.lineMidY - height / 2).rounded(), width: width, height: height)
    }

    static func centred(_ size: NSSize, in slot: NSRect) -> NSRect {
        NSRect(x: slot.midX - size.width / 2, y: slot.midY - size.height / 2, width: size.width, height: size.height)
    }

    static func scaled(_ frame: NSRect, by scale: CGFloat) -> NSRect {
        NSRect(
            x: frame.midX - frame.width * scale / 2, y: frame.midY - frame.height * scale / 2,
            width: frame.width * scale, height: frame.height * scale)
    }

    static func scaling(_ scale: CGFloat, about point: NSPoint, _ body: () -> Void) {
        scaling(scale, from: point, to: point, body)
    }

    static func scaling(_ scale: CGFloat, from rest: NSPoint, to shown: NSPoint, _ body: () -> Void) {
        guard scale != 1 else { return body() }
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: shown.x, yBy: shown.y)
        transform.scaleX(by: scale, yBy: scale)
        transform.translateX(by: -rest.x, yBy: -rest.y)
        transform.concat()
        body()
        NSGraphicsContext.restoreGraphicsState()
    }
}

extension CandidateView.Metrics {
    static let magnifyOutset: CGFloat = 3
}
