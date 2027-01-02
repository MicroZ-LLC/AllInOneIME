import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension CandidateView {
    func panelHidden() { accessibility.cancel() }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .list }
    override func accessibilityLabel() -> String? { PanelAccessibility.listLabel }
    override func accessibilityChildren() -> [Any]? {
        let footer = NSRect(x: 0, y: footerY, width: bounds.width, height: max(bounds.height - footerY, 0))
        return accessibility.children(model, rowFrame: { [self] in shownRowFrame($0) },
                                      headerFrame: headerFrame, statusFrame: statusFrame, footerFrame: footer, settings: settingsButton)
    }

    func fitRows(height: CGFloat, rowsTop: CGFloat, rowsBottom: CGFloat, width: CGFloat) {
        if let chatLook { return chatLook.fit(self, height: height, rowsTop: rowsTop, rowsBottom: rowsBottom, width: width) }
        let previous = rowsShift
        rowsShift = 0
        rowsClip = nil
        overflow = 0
        guard !model.horizontal, let maxHeight, height > maxHeight, rowsBottom > rowsTop else { return }
        overflow = min(height - maxHeight, rowsBottom - rowsTop - 40)
        guard overflow > 0 else { overflow = 0; return }
        let room = rowsBottom - rowsTop - overflow
        let highlighted = model.highlighted.flatMap { rowLayouts.indices.contains($0) ? rowLayouts[$0].frame : nil }
        var shift = overflow
        if !model.transcript {
            shift = CandidateLayout.scrollOffset(from: previous, showing: highlighted, top: rowsTop, visible: room, overflow: overflow)
        } else if let highlighted, model.highlighted != rowLayouts.count - 1 {
            shift = min(shift, max(highlighted.minY - rowsTop, 0))
        }
        if let scrolled { shift = min(max(scrolled, 0), overflow) }
        rowsShift = shift
        rowsClip = NSRect(x: 0, y: rowsTop, width: width, height: room)
        for i in rowLayouts.indices {
            rowLayouts[i].frame.origin.y -= shift
            rowLayouts[i].textFrame.origin.y -= shift
            rowLayouts[i].labelFrame.origin.y -= shift
            rowLayouts[i].iconFrame?.origin.y -= shift
            rowLayouts[i].lineMidY -= shift
        }
        skeletons = skeletons.map { ($0.frame.offsetBy(dx: 0, dy: -shift), $0.keycap?.offsetBy(dx: 0, dy: -shift), $0.bar.offsetBy(dx: 0, dy: -shift)) }
        statusFrame?.origin.y -= overflow
        footerY -= overflow
    }

    func isHeader(_ index: Int) -> Bool {
        index == 0 && !model.horizontal && !model.transcript && model.rows.first.map { $0.kind == .original && $0.label == "0" } == true
    }

    func layoutHandoff(_ handoff: PanelModel.Handoff, top: CGFloat) -> (bottom: CGFloat, width: CGFloat) {
        let left = Metrics.padding + Metrics.rowInsetX
        let title = Self.measure(handoffTitle(handoff), minHeight: 0)
        handoffTitleFrame = NSRect(x: left, y: top + Metrics.rowInsetY, width: Metrics.maxTextWidth, height: title.height)
        var width = title.width
        var y = top + Metrics.rowInsetY + title.height + (handoff.choices.isEmpty ? 0 : Metrics.handoffTitleGap)
        let font = Fonts.handoff
        let lineHeight = max(Metrics.smallKeycapHeight, ceil(font.ascender - font.descender + font.leading)) + 2 * Metrics.handoffInsetY
        let perLine = handoff.choices.count <= 4 ? 4 : 3
        var x = left - Metrics.handoffInsetX
        for (index, choice) in handoff.choices.enumerated() {
            if index > 0, index % perLine == 0 {
                x = left - Metrics.handoffInsetX
                y += lineHeight
            } else if index > 0 {
                x += Metrics.handoffGap
            }
            let key = choice.shortcut.isEmpty ? -5 : Self.smallKeycapWidth(choice.shortcut)
            let target = NSRect(x: x, y: y, width: Metrics.handoffInsetX * 2 + key + 5 + ceil(Self.width(choice.name, font)), height: lineHeight)
            let keycap = NSRect(x: target.minX + Metrics.handoffInsetX, y: (target.midY - Metrics.smallKeycapHeight / 2).rounded(),
                                width: key, height: Metrics.smallKeycapHeight)
            handoffTargets.append(HandoffTarget(shortcut: choice.shortcut, name: choice.name, keycapFrame: keycap, targetFrame: target))
            x = target.maxX
            width = max(width, target.maxX - Metrics.handoffInsetX - left)
        }
        if !handoff.choices.isEmpty { y += lineHeight - Metrics.handoffInsetY }
        return (y + Metrics.rowInsetY, width)
    }
}
