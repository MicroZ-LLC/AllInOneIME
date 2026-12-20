import AllInOneIMECore
import AppKit

extension CandidateView {
    static func cellTextLimit(index: Int, label: CGFloat) -> CGFloat {
        guard index == 0 else { return Metrics.maxCellTextWidth }
        return max(Metrics.maxCellTextWidth, floor(Metrics.maxRowWidth - 2 * (Metrics.padding + Metrics.rowInsetX) - label) - 2)
    }

    static func cell(_ row: PanelModel.Row, limit: CGFloat,
                     text: (PanelModel.Row) -> NSAttributedString) -> (width: CGFloat, cut: CGFloat?, drawn: PanelModel.Row?) {
        var shown = text(row), drawn: PanelModel.Row?
        if ceil(shown.size().width) > limit, !row.comment.isEmpty {
            var bare = row
            bare.comment = ""
            (shown, drawn) = (text(bare), bare)
        }
        let width = ceil(shown.size().width)
        let cut = width > limit ? limit : nil
        return ((cut.map { ceil(fitted(shown, width: $0).size().width) } ?? width) + 1, cut, drawn)
    }

    static let glassBase = NSColor(white: 0.16, alpha: 0.75)
}
