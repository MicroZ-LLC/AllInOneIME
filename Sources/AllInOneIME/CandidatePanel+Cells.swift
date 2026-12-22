import AllInOneIMECore
import AppKit

extension CandidateView {
    struct CellFit {
        var width: CGFloat
        var cut: CGFloat?
        var drawn: PanelModel.Row?
        var parts: RowParts?
    }

    static func cellTextLimit(index: Int, label: CGFloat) -> CGFloat {
        guard index == 0 else { return Metrics.maxCellTextWidth }
        return max(Metrics.maxCellTextWidth, floor(Metrics.maxRowWidth - 2 * (Metrics.padding + Metrics.rowInsetX) - label) - 2)
    }

    static func magnifiedCellLimit(_ limit: CGFloat, label: CGFloat) -> CGFloat {
        min(limit, floor(Metrics.maxRowWidth - 2 * Metrics.padding - peakScale * (2 * Metrics.rowInsetX + label + 1)))
    }

    func fitCell(_ row: PanelModel.Row, limit: CGFloat, label: CGFloat = 0) -> CellFit {
        if let parts = rowParts(row, header: false, limit: Self.magnifiedCellLimit(limit, label: label), truncating: false) {
            return CellFit(width: parts.textWidth + 1, cut: nil, drawn: nil, parts: parts)
        }
        let text = { (row: PanelModel.Row) in self.rowText(row, header: false, selected: true) }
        var shown = text(row), drawn: PanelModel.Row?
        if ceil(shown.size().width) > limit, !row.comment.isEmpty {
            var bare = row
            bare.comment = ""
            (shown, drawn) = (text(bare), bare)
        }
        let width = ceil(shown.size().width)
        let cut = width > limit ? limit : nil
        return CellFit(width: (cut.map { ceil(Self.fitted(shown, width: $0).size().width) } ?? width) + 1, cut: cut, drawn: drawn, parts: nil)
    }

    func layoutCells(top: CGFloat) -> (bottom: CGFloat, width: CGFloat) {
        let p = Metrics.padding
        let font = Fonts.candidate
        let lineHeight = ceil(font.ascender - font.descender + font.leading)
        let height = max(lineHeight, Metrics.keycapSize)
        var labelWidths: [CGFloat] = [], cells: [CellFit] = []
        let ownWidths = model.rows.map { $0.label.isEmpty ? 0 : Self.keycapWidth($0.label) + Metrics.cellLabelGap }
        let spare = model.lines.isEmpty ? 0 : ownWidths.max() ?? 0
        for (index, row) in model.rows.enumerated() {
            labelWidths.append(row.label.isEmpty ? spare : ownWidths[index])
            cells.append(fitCell(row, limit: Self.cellTextLimit(index: index, label: labelWidths[index]),
                                 label: labelWidths[index]))
        }
        let sizes = zip(labelWidths, cells).map { label, cell in
            let natural = Metrics.rowInsetX * 2 + label + cell.width
            return CGSize(width: cell.parts == nil ? natural : ceil(Self.peakScale * natural), height: height + 2 * Metrics.rowInsetY)
        }
        let frames = cellFrames(sizes, maxWidth: Metrics.maxRowWidth - 2 * p)
        for (index, cell) in frames.enumerated() {
            let frame = cell.offsetBy(dx: p, dy: top)
            let midY = frame.midY
            let left = Self.restCell(frame).minX + Metrics.rowInsetX
            let textFrame = NSRect(x: left + labelWidths[index], y: (midY - lineHeight / 2).rounded(),
                                   width: cells[index].width, height: lineHeight)
            let labelFrame = model.rows[index].label.isEmpty ? NSRect.zero
                : NSRect(x: left, y: (midY - Metrics.keycapSize / 2).rounded(),
                         width: labelWidths[index] - Metrics.cellLabelGap, height: Metrics.keycapSize)
            rowLayouts.append(RowLayout(frame: frame, textFrame: textFrame, labelFrame: labelFrame, iconFrame: nil, cut: cells[index].cut,
                                        lineMidY: midY, drawn: cells[index].drawn, parts: cells[index].parts))
        }
        return (top + (frames.map(\.maxY).max() ?? 0), (frames.map(\.maxX).max() ?? 0) + 2 * p)
    }

    private func cellFrames(_ sizes: [CGSize], maxWidth: CGFloat) -> [CGRect] {
        guard !model.lines.isEmpty else {
            return CandidateLayout.flow(sizes, spacing: Metrics.cellSpacing, lineSpacing: Metrics.cellLineSpacing, maxWidth: maxWidth)
        }
        return CandidateLayout.lines(sizes, lines: model.lines, spacing: Metrics.cellSpacing,
                                     lineSpacing: Metrics.cellLineSpacing, maxWidth: maxWidth)
    }

    static let glassBase = NSColor(white: 0.16, alpha: 0.75)
}

extension CandidatePanel {
    static func onTheSameLine(_ a: NSRect, _ b: NSRect) -> Bool {
        let (a, b) = (usable(a), usable(b))
        return b.midY >= a.minY - 1 && b.midY <= a.maxY + 1
    }

    static func usable(_ anchor: NSRect) -> NSRect {
        guard anchor.origin == .zero || !anchor.origin.x.isFinite || !anchor.origin.y.isFinite else { return anchor }
        let mouse = NSEvent.mouseLocation
        return NSRect(x: mouse.x, y: mouse.y - 18, width: 0, height: 18)
    }

    static func screen(for anchor: NSRect) -> NSScreen? {
        let anchor = usable(anchor)
        return NSScreen.screens.first { $0.frame.contains(anchor.origin) } ?? NSScreen.main
    }
}
