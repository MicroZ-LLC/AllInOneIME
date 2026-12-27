import AllInOneIMECore
import AllInOneIMEMac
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
        return CellFit(
            width: (cut.map { ceil(Self.fitted(shown, width: $0).size().width) } ?? width) + 1, cut: cut, drawn: drawn, parts: nil)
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
            cells.append(
                fitCell(
                    row, limit: Self.cellTextLimit(index: index, label: labelWidths[index]),
                    label: labelWidths[index]))
        }
        let sizes = zip(labelWidths, cells).map { label, cell in
            let natural = Metrics.rowInsetX * 2 + label + cell.width
            return CGSize(width: cell.parts == nil ? natural : ceil(Self.peakScale * natural), height: height + 2 * Metrics.rowInsetY)
        }
        let frames = cellFrames(sizes, maxWidth: Metrics.maxCellsWidth - 2 * p)
        for (index, cell) in frames.enumerated() {
            guard !cell.isEmpty else {
                rowLayouts.append(RowLayout(frame: .zero, textFrame: .zero, labelFrame: .zero, iconFrame: nil, lineMidY: 0))
                continue
            }
            let frame = cell.offsetBy(dx: p, dy: top)
            let midY = frame.midY
            let left = Self.restCell(frame).minX + Metrics.rowInsetX
            let textFrame = NSRect(
                x: left + labelWidths[index], y: (midY - lineHeight / 2).rounded(),
                width: cells[index].width, height: lineHeight)
            let labelFrame =
                model.rows[index].label.isEmpty
                ? NSRect.zero
                : NSRect(
                    x: left, y: (midY - Metrics.keycapSize / 2).rounded(),
                    width: labelWidths[index] - Metrics.cellLabelGap, height: Metrics.keycapSize)
            rowLayouts.append(
                RowLayout(
                    frame: frame, textFrame: textFrame, labelFrame: labelFrame, iconFrame: nil, cut: cells[index].cut,
                    lineMidY: midY, drawn: cells[index].drawn, parts: cells[index].parts))
        }
        let shown = frames.filter { !$0.isEmpty }
        return (top + (shown.map(\.maxY).max() ?? 0), (shown.map(\.maxX).max() ?? 0) + 2 * p)
    }

    private func cellFrames(_ sizes: [CGSize], maxWidth: CGFloat) -> [CGRect] {
        guard !model.lines.isEmpty else {
            (openWindow, openColumns) = (nil, nil)
            return CandidateLayout.flow(sizes, spacing: Metrics.cellSpacing, lineSpacing: Metrics.cellLineSpacing, maxWidth: maxWidth)
        }
        let list = OpenColumns.List(input: model.inputLine, header: model.header)
        let kept = openColumns.flatMap { $0.list == list ? $0.widths : nil } ?? []
        let grid = OpenRowGrid(
            pages: model.lines.map { Array(sizes[$0.clamped(to: sizes.indices)]) }, keeping: kept,
            spacing: Metrics.cellSpacing, lineSpacing: Metrics.cellLineSpacing, maxWidth: maxWidth)
        openColumns = OpenColumns(list: list, widths: grid.columns)
        let lineCounts = grid.pages.map(OpenRowGrid.lineCount)
        let window = CandidateLayout.visiblePages(lines: lineCounts, current: model.line ?? 0, from: openWindow?.lowerBound ?? 0, limit: 5)
        openWindow = window
        let gap = window.contains { lineCounts[$0] > 1 } ? Metrics.pageGap : Metrics.cellLineSpacing
        var frames = [CGRect](repeating: .zero, count: sizes.count)
        var top: CGFloat = 0
        for page in window {
            for (index, cell) in zip(model.lines[page], grid.pages[page]) where frames.indices.contains(index) {
                frames[index] = cell.offsetBy(dx: 0, dy: top)
            }
            top += (grid.pages[page].map(\.maxY).max() ?? 0) + gap
        }
        return frames
    }

    struct OpenColumns {
        struct List: Equatable {
            var input: String?
            var header: [String]
        }
        var list: List
        var widths: [CGFloat]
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

    static let glassBase = background.withAlphaComponent(0.75)
}

extension CandidateView.Metrics {
    static let pageGap: CGFloat = 6
    static let maxCellsWidth: CGFloat = 690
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
