import AllInOneIMECore
import AppKit

/// The candidates in a row and the panel's base in the dark (the preview beside it has it too: ImagePreview.swift): kept
/// out of CandidatePanel.swift, which is over the size limit.
extension CandidateView {
    /// The most of a candidate's text its cell in a row shows before it is cut short with "…" (`layoutCells`): the first
    /// (the whole sentence typed, what Space inserts) as much as a line of the row leaves beside its number (`label`: its
    /// keycap and gap), the others `Metrics.maxCellTextWidth`, so that one long candidate doesn't push the short ones
    /// apart (owner, 0.7.8: the sentence was cut at 280 pt with the row's room to spare).
    static func cellTextLimit(index: Int, label: CGFloat) -> CGFloat {
        guard index == 0 else { return Metrics.maxCellTextWidth }
        // Whole points, less the 1 pt the cell adds after its measured text: never wider than a line (`CandidateLayout.flow`).
        return max(Metrics.maxCellTextWidth, floor(Metrics.maxRowWidth - 2 * (Metrics.padding + Metrics.rowInsetX) - label) - 2)
    }

    /// A candidate's cell in a row (`layoutCells`): its text's width (and the 1 pt the cell adds after it), the width it
    /// is cut short to with "…" when too long for `limit` (its cell as wide as what's left of it: no gap after the "…"),
    /// and the row as drawn where that differs. Its reading (the grey comment, "[wo shi yi ge zhong guo ren]") is drawn
    /// only where the candidate and it fit together, never cut ("[wo shi yi ge zhong guo r…"); the row keeps it for
    /// VoiceOver. `text` is the row's text as drawn.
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

    /// Under the rows on the system's glass in the dark (`draw`): the panel's own color, mostly opaque, so that the
    /// secondary text keeps its contrast over any page behind (a white one turned the glass mid-gray). The selection's
    /// tint is worked out against that color (`palette`), which this keeps the panel close to.
    static let glassBase = NSColor(white: 0.16, alpha: 0.75)
}
