import Foundation
import Testing

@Suite(.serialized)
struct DockMagnifyClearanceTests {
    @Test func theFirstRowsHighlightKeepsFivePointsFromTheInputLinesSeparator() throws {
        try DockMagnifyClearanceChild.child.run("top")
    }

    @Test func theLastRowsHighlightKeepsSixPointsFromTheFooterLine() throws {
        try DockMagnifyClearanceChild.child.run("bottom")
    }

    @Test func aSevenRowCommandPanelKeepsBothClearances() throws {
        try DockMagnifyClearanceChild.child.run("seven")
    }
}

private enum DockMagnifyClearanceChild {
    static let child = DockMagnifyChild(name: "clearance", scenarios: [
        ("top", "Clearance.top()"), ("bottom", "Clearance.bottom()"), ("seven", "Clearance.seven()")],
        body: body, seams: false)

    static let body = #"""
        @MainActor enum Clearance {
            static func view(_ model: PanelModel, selected: Int) -> CandidateView {
                let view = CandidateView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
                var copy = model
                copy.highlighted = selected
                view.model = copy
                return view
            }

            static func above(_ label: String, _ model: PanelModel) {
                let view = view(model, selected: 0)
                guard let rule = view.topRuleY, let row = view.rowFrame(0) else {
                    Check.expect(false, "\(label): no input line separator or no first row")
                    return
                }
                Check.expect(row.minY - rule >= 5, "\(label): first row highlight must be at least 5 pt below the separator, saw \(row.minY - rule)")
            }

            static func below(_ label: String, _ model: PanelModel) {
                let last = model.rows.count - 1
                let view = view(model, selected: last)
                guard let row = view.rowFrame(last) else {
                    Check.expect(false, "\(label): no last row")
                    return
                }
                Check.expect(view.footerY - row.maxY >= 6, "\(label): last row highlight must be at least 6 pt above the footer line, saw \(view.footerY - row.maxY)")
            }

            static func top() {
                above("candidate panel", Fixtures.candidatePanel())
                above("command panel", Fixtures.commandPanel())
                above("long command panel", Fixtures.longCommandPanel())
                var twoLine = Fixtures.twoLinePanel()
                twoLine.input = PanelModel.Input(text: "hello", caret: 5)
                above("two-line panel", twoLine)
                above("icon command panel", Fixtures.iconPanel())
            }

            static func bottom() {
                below("candidate panel", Fixtures.candidatePanel())
                below("command panel", Fixtures.commandPanel())
                below("long command panel", Fixtures.longCommandPanel())
                below("two-line panel", Fixtures.twoLinePanel())
            }

            static func seven() {
                let model = Fixtures.commandPanel()
                Check.expect(model.rows.count == 7, "fixture should have seven rows")
                above("seven rows", model)
                below("seven rows", model)
            }
        }

        """#
}
