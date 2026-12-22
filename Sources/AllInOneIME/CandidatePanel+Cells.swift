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
            guard !cell.isEmpty else {
                rowLayouts.append(RowLayout(frame: .zero, textFrame: .zero, labelFrame: .zero, iconFrame: nil, lineMidY: 0))
                continue
            }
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
        let shown = frames.filter { !$0.isEmpty }
        return (top + (shown.map(\.maxY).max() ?? 0), (shown.map(\.maxX).max() ?? 0) + 2 * p)
    }

    private func cellFrames(_ sizes: [CGSize], maxWidth: CGFloat) -> [CGRect] {
        let flow = { (sizes: [CGSize]) in
            CandidateLayout.flow(sizes, spacing: Metrics.cellSpacing, lineSpacing: Metrics.cellLineSpacing, maxWidth: maxWidth)
        }
        guard !model.lines.isEmpty else {
            openWindow = nil
            return flow(sizes)
        }
        let pages = model.lines.map { page in flow(Array(sizes[page.clamped(to: sizes.indices)])) }
        let lineCounts = pages.map { Set($0.map(\.minY)).count }
        let window = CandidateLayout.visiblePages(lines: lineCounts, current: model.line ?? 0, from: openWindow?.lowerBound ?? 0, limit: 5)
        openWindow = window
        let gap = window.contains { lineCounts[$0] > 1 } ? Metrics.pageGap : Metrics.cellLineSpacing
        let columns = columnStarts(sizes, lineCounts: lineCounts, maxWidth: maxWidth)
        var frames = [CGRect](repeating: .zero, count: sizes.count)
        var top: CGFloat = 0
        for page in window {
            for (column, (index, cell)) in zip(model.lines[page], pages[page]).enumerated() where frames.indices.contains(index) {
                var placed = cell.offsetBy(dx: 0, dy: top)
                if lineCounts[page] == 1, columns.indices.contains(column) { placed.origin.x = columns[column] }
                frames[index] = placed
            }
            top += (pages[page].map(\.maxY).max() ?? 0) + gap
        }
        return frames
    }

    private func columnStarts(_ sizes: [CGSize], lineCounts: [Int], maxWidth: CGFloat) -> [CGFloat] {
        var widths: [CGFloat] = []
        for (page, count) in zip(model.lines, lineCounts) where count == 1 {
            for (column, size) in sizes[page.clamped(to: sizes.indices)].enumerated() {
                if column == widths.count { widths.append(0) }
                widths[column] = max(widths[column], size.width)
            }
        }
        var starts: [CGFloat] = []
        var x: CGFloat = 0
        for width in widths {
            starts.append(x)
            x += width + Metrics.cellSpacing
        }
        return x - Metrics.cellSpacing <= maxWidth ? starts : []
    }

    func drawPageRules() {
        let pages = model.lines.compactMap { page -> (top: CGFloat, bottom: CGFloat, wraps: Bool)? in
            let frames = page.compactMap { rowLayouts.indices.contains($0) && !rowLayouts[$0].frame.isEmpty ? rowLayouts[$0].frame : nil }
            guard let top = frames.map(\.minY).min(), let bottom = frames.map(\.maxY).max() else { return nil }
            return (top, bottom, Set(frames.map(\.minY)).count > 1)
        }
        guard pages.contains(where: \.wraps) else { return }
        let inset = Metrics.padding + Metrics.rowInsetX
        for (above, below) in zip(pages, pages.dropFirst()) {
            Self.hairline(y: (above.bottom + below.top) / 2, from: inset, to: bounds.width - inset)
        }
    }

    static func isKey(_ label: String) -> Bool {
        guard let first = label.first else { return false }
        return first.isNumber || first.isLetter || "⏎↩⌘⌥⇧⌃".contains(first)
    }

    static let glassBase = NSColor(white: 0.16, alpha: 0.75)
}

extension CandidateView.Metrics {
    static let pageGap: CGFloat = 6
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
