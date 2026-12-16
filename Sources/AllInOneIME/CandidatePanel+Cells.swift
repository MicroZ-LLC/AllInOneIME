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

    /// Under the rows on the system's glass in the dark (`draw`): the panel's own color, mostly opaque, so that the
    /// secondary text keeps its contrast over any page behind (a white one turned the glass mid-gray). The selection's
    /// tint is worked out against that color (`palette`), which this keeps the panel close to.
    static let glassBase = NSColor(white: 0.16, alpha: 0.75)
}
