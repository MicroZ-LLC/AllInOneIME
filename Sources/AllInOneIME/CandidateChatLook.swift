import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension CandidateView {
    static var chatLook: CandidateChatLook?
    var chatLook: CandidateChatLook? { model.chat == nil ? nil : Self.chatLook }
}

@MainActor
protocol CandidateChatLook {
    var labelColumn: CGFloat { get }
    func header(_ view: CandidateView, _ chat: PanelModel.Chat) -> NSAttributedString
    func layoutRow(_ view: CandidateView, _ row: PanelModel.Row, top: CGFloat, inset: CGFloat) -> (layout: CandidateView.RowLayout, width: CGFloat)
    func layoutInput(_ view: CandidateView, top: CGFloat, inset: CGFloat) -> (bottom: CGFloat, width: CGFloat)?
    func fit(_ view: CandidateView, height: CGFloat, rowsTop: CGFloat, rowsBottom: CGFloat, width: CGFloat)
    func drawRow(_ view: CandidateView, _ row: PanelModel.Row, index: Int, layout: CandidateView.RowLayout, dark: Bool)
    func drawField(_ view: CandidateView, dark: Bool)
    func beginFade(_ view: CandidateView) -> Bool
    func endFade(_ view: CandidateView, _ begun: Bool)
    func drawMarks(_ view: CandidateView, dark: Bool)
    func mouse(_ view: CandidateView, _ event: NSEvent?) -> Bool
}
