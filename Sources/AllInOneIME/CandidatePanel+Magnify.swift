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
    var secondLine: NSRect? = nil
}

struct PlacedRow {
    var parts: MagnifiedParts
    var anchor: NSPoint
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
        for (index, frame) in frames.enumerated() where abs(CGFloat(index) - span.before) < reach || abs(CGFloat(index) - span.now) < reach {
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

    func magnifyScale(_ index: Int) -> CGFloat {
        guard rowLayouts.indices.contains(index), rowLayouts[index].parts != nil else { return 1 }
        return Self.magnification(of: index, at: magnifyFocus)
    }

    func magnifiedParts(_ index: Int) -> MagnifiedParts? { placedRow(index)?.parts }

    var selectionFrame: NSRect? {
        guard let highlighted = model.highlighted, rowLayouts.indices.contains(highlighted) else { return nil }
        return rowLayouts[highlighted].frame
    }

    private var showsMotion: Bool {
        window?.isVisible == true && (window?.alphaValue ?? 0) > 0 && !Self.magnifyReducesMotion()
    }

    func retargetFocus(from old: PanelModel) {
        let time = Self.magnifyClock(), animated = showsMotion
        var moving = false
        if let target = model.highlighted {
            let sameList = old.rows == model.rows && old.horizontal == model.horizontal
            moving = rowMotion.retarget(to: target, from: old.highlighted, sameList: sameList, animated: animated, at: time)
        }
        if model.candidates != nil {
            let previous = old.candidates == nil ? nil : old.candidatesHighlighted
            moving = pillMotion.retarget(to: model.candidatesHighlighted, from: previous, sameList: old.candidates == model.candidates,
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
        if model.highlighted != nil { area = area.union(MagnifyFocus.affected(rowLayouts.map(\.frame), rowMotion.advance(at: time))) }
        if model.candidates != nil { area = area.union(MagnifyFocus.affected(pills.map(\.frame), pillMotion.advance(at: time))) }
        if !area.isNull { setNeedsDisplay(area.insetBy(dx: -2, dy: -4)) }
        guard !rowMotion.isMoving(at: time), !pillMotion.isMoving(at: time) else { return }
        link.invalidate()
        focusLink = nil
    }

    func placedRow(_ index: Int) -> PlacedRow? {
        guard rowLayouts.indices.contains(index), model.rows.indices.contains(index) else { return nil }
        let layout = rowLayouts[index], row = model.rows[index], selected = index == model.highlighted
        let action = actionArea(layout, row)
        guard let parts = layout.parts else {
            let first = Self.line(of: primaryText(row, header: layout.header, selected: selected), font: Fonts.text(for: row.kind, selected: selected))
            let plain = MagnifiedParts(scale: 1, primary: layout.textFrame, baseline: layout.textFrame.minY + first.baseline,
                                       keycap: layout.labelFrame.isEmpty ? nil : layout.labelFrame, description: nil, descriptionText: nil,
                                       action: action)
            return PlacedRow(parts: plain, anchor: layout.textFrame.origin)
        }
        let scale = magnifyScale(index)
        let unscaled = NSSize(width: selected ? parts.selectedWidth : parts.regularWidth, height: parts.line.height)
        let top = layout.textFrame.minY, baseline = top + parts.line.baseline
        var primary = NSRect(x: layout.textFrame.minX, y: baseline - scale * parts.line.baseline, width: scale * unscaled.width,
                             height: scale * unscaled.height)
        var anchor = NSPoint(x: primary.minX, y: baseline)
        if parts.centred {
            let slot = NSRect(x: layout.textFrame.minX, y: top, width: parts.reserved, height: parts.line.height)
            primary = Self.scaled(Self.centred(unscaled, in: slot), by: scale)
            anchor = NSPoint(x: slot.midX, y: slot.midY)
        }
        let descriptionX = layout.textFrame.minX + parts.reserved + Metrics.descriptionGap
        let description = parts.description.map { _ in
            NSRect(x: descriptionX, y: baseline - parts.descriptionLine.baseline, width: parts.descriptionWidth, height: parts.descriptionLine.height)
        }
        let second = parts.secondHeight > 0
            ? NSRect(x: layout.textFrame.minX, y: top + parts.secondOffset, width: parts.secondWidth, height: parts.secondHeight) : nil
        let keycap = layout.labelFrame.isEmpty || layout.header ? nil : Self.scaled(layout.labelFrame, by: scale)
        let shown = MagnifiedParts(scale: scale, primary: primary, baseline: primary.minY + scale * parts.line.baseline, keycap: keycap,
                                   description: description, descriptionText: parts.description, action: action, secondLine: second)
        return PlacedRow(parts: shown, anchor: anchor)
    }

    private func actionArea(_ layout: RowLayout, _ row: PanelModel.Row) -> NSRect? {
        let width = trailingWidth(row, header: layout.header)
        guard !model.horizontal, width > 0 else { return nil }
        let height = row.tag != nil && !layout.header ? Metrics.tagHeight : Metrics.smallKeycapHeight
        return NSRect(x: layout.frame.maxX - Metrics.rowInsetX - width, y: (layout.lineMidY - height / 2).rounded(), width: width, height: height)
    }

    static func centred(_ size: NSSize, in slot: NSRect) -> NSRect {
        NSRect(x: slot.midX - size.width / 2, y: slot.midY - size.height / 2, width: size.width, height: size.height)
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
