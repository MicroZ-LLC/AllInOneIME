import Foundation
import Testing

@Suite(.serialized)
struct DockMagnifyLayoutTests {
    @Test func everyRowFitsInItsFrameAtPeakWithTwelvePointsBetweenDescriptionAndAction() throws {
        try DockMagnifyLayoutChild.child.run("reserved")
    }

    @Test func thePanelNeverChangesSizeWhateverIsSelectedOrWhereTheFocusIs() throws {
        try DockMagnifyLayoutChild.child.run("steady")
    }

    @Test func thePrimaryTextsLeftEdgeIsTheSameOnEveryRowAtEverySelectionAndMidAnimation() throws {
        try DockMagnifyLayoutChild.child.run("leftEdge")
    }

    @Test func thePrimaryTextStaysAnchoredAtItsLeftEdgeAndBaselineWhenItScales() throws {
        try DockMagnifyLayoutChild.child.run("anchored")
    }

    @Test func theNumberKeycapScalesAboutItsOwnCentre() throws {
        try DockMagnifyLayoutChild.child.run("keycap")
    }

    @Test func theDescriptionAndTheActionAreNeverScaledAndNeverMove() throws {
        try DockMagnifyLayoutChild.child.run("unscaled")
    }

    @Test func theSelectionHighlightIsExactlyTheRowsFrameAtRestAndNeverGrowsMidAnimation() throws {
        try DockMagnifyLayoutChild.child.run("highlight")
    }

    @Test func everyRowKeepsItsHeightAndPlaceWhateverIsSelectedOrNot() throws {
        try DockMagnifyLayoutChild.child.run("heights")
    }

    @Test func aLongDescriptionIsCutWithAnEllipsisAtPeakAndNeverThePrimaryText() throws {
        try DockMagnifyLayoutChild.child.run("truncation")
    }

    @Test func whatTheFirstLineShowsIsTheSameWhicheverRowIsSelected() throws {
        try DockMagnifyLayoutChild.child.run("sameText")
    }
}

private enum DockMagnifyLayoutChild {
    static let child = DockMagnifyChild(name: "layout", scenarios: [
        ("reserved", "Layout.reserved()"), ("steady", "Layout.steady()"), ("leftEdge", "Layout.leftEdge()"),
        ("anchored", "Layout.anchored()"), ("keycap", "Layout.keycap()"), ("unscaled", "Layout.unscaled()"),
        ("highlight", "Layout.highlight()"), ("heights", "Layout.heights()"), ("truncation", "Layout.truncation()"),
        ("sameText", "Layout.sameText()")], body: body)

    static let body = #"""
        @MainActor enum Layout {
            static var panels: [(String, PanelModel)] {
                [("command", Fixtures.commandPanel()), ("candidate", Fixtures.candidatePanel()),
                 ("long", Fixtures.longCommandPanel()), ("twoLine", Fixtures.twoLinePanel())]
            }

            static func naturalWidth(_ row: PanelModel.Row) -> CGFloat {
                NSAttributedString(string: row.text, attributes: [.font: CandidateView.Fonts.text(for: row.kind)]).size().width
            }

            static func reserved() {
                for (name, model) in panels {
                    let view = Rig.rest(model)
                    let count = model.rows.count
                    for index in 0..<count {
                        let label = "\(name) row \(index)"
                        view.model.highlighted = Rig.far(index, count)
                        let resting = Rig.parts(view, index)
                        view.model.highlighted = index
                        let peak = Rig.parts(view, index)
                        guard let frame = view.rowFrame(index) else {
                            Check.expect(false, "\(label) has no frame")
                            continue
                        }
                        Check.near(peak.scale, 1.12, "\(label) scale when selected")
                        Check.near(resting.scale, 1, "\(label) scale when two or more rows away")
                        Check.near(peak.primary.width, 1.12 * Fixtures.width(model.rows[index], selected: true),
                                   "\(label) primary width at peak vs 1.12 x its width in the selected font", tolerance: 1)
                        Check.near(resting.primary.width, Fixtures.width(model.rows[index], selected: false),
                                   "\(label) primary width at scale 1 vs its width in the regular font", tolerance: 1)
                        Check.expect(resting.primary.width >= naturalWidth(model.rows[index]) - 1,
                                     "\(label) primary text cut: drawn \(resting.primary.width), natural \(naturalWidth(model.rows[index]))")
                        Check.inside(peak.primary, frame, "\(label) primary at peak")
                        if let description = peak.description { Check.inside(description, frame, "\(label) description") }
                        if let action = peak.action { Check.inside(action, frame, "\(label) action") }
                        if model.rows[index].action != nil { Check.expect(peak.action != nil, "\(label) selected shows no action area") }
                        if let description = peak.description, let action = peak.action {
                            Check.expect(action.minX - description.maxX >= 12,
                                         "\(label) gap between description and action: expected at least 12, saw \(action.minX - description.maxX)")
                        }
                    }
                }
            }

            static func steady() {
                for (name, model) in panels + [("horizontal", Fixtures.horizontalPanel())] {
                    let view = Rig.rest(model)
                    var sizes: [NSSize] = []
                    for index in 0..<model.rows.count {
                        view.model.highlighted = index
                        sizes.append(view.contentSize)
                    }
                    for (index, size) in sizes.enumerated() {
                        Check.expect(size == sizes[0], "\(name) contentSize with row \(index) selected: expected \(sizes[0]), saw \(size)")
                    }
                }
                let model = Fixtures.commandPanel()
                var expected: NSSize?
                Rig.each(model, from: 0, to: 6, steps: 16) { view, step in
                    expected = expected ?? view.contentSize
                    Check.expect(view.contentSize == expected, "contentSize at step \(step) (focus \(String(describing: view.magnifyFocus))): expected \(String(describing: expected)), saw \(view.contentSize)")
                }
            }

            static func leftEdge() {
                for (name, model) in panels {
                    let view = Rig.rest(model)
                    for selected in 0..<model.rows.count {
                        view.model.highlighted = selected
                        Check.near(view.magnifyScale(selected), 1.12, "\(name) row \(selected) scale when selected")
                        let edges = (0..<model.rows.count).map { Rig.parts(view, $0).primary.minX }
                        for (index, edge) in edges.enumerated() {
                            Check.near(edge, edges[0], "\(name) row \(index) primary minX with row \(selected) selected")
                        }
                    }
                }
                Rig.each(Fixtures.commandPanel(), from: 0, to: 4) { view, step in
                    let edges = (0..<7).map { Rig.parts(view, $0).primary.minX }
                    for (index, edge) in edges.enumerated() {
                        Check.near(edge, edges[0], "step \(step) row \(index) primary minX (focus \(String(describing: view.magnifyFocus)))")
                    }
                }
            }

            static func anchored() {
                for (name, model) in panels {
                    let view = Rig.rest(model)
                    let count = model.rows.count
                    for index in 0..<count {
                        view.model.highlighted = Rig.far(index, count)
                        let resting = Rig.parts(view, index)
                        view.model.highlighted = index
                        let peak = Rig.parts(view, index)
                        Check.near(peak.scale, 1.12, "\(name) row \(index) scale when selected")
                        Check.near(peak.primary.minX, resting.primary.minX, "\(name) row \(index) primary minX at 1.12 vs 1")
                        Check.near(peak.baseline, resting.baseline, "\(name) row \(index) baseline at 1.12 vs 1")
                    }
                }
            }

            static func keycap() {
                for (name, model) in panels {
                    let view = Rig.rest(model)
                    let count = model.rows.count
                    for index in 0..<count {
                        view.model.highlighted = Rig.far(index, count)
                        let resting = Rig.parts(view, index)
                        view.model.highlighted = index
                        let peak = Rig.parts(view, index)
                        guard let before = resting.keycap, let after = peak.keycap else {
                            Check.expect(false, "\(name) row \(index) has no keycap")
                            continue
                        }
                        Check.near(after.midX, before.midX, "\(name) row \(index) keycap midX")
                        Check.near(after.midY, before.midY, "\(name) row \(index) keycap midY")
                        Check.near(after.width, 1.12 * before.width, "\(name) row \(index) keycap width")
                        Check.near(after.height, 1.12 * before.height, "\(name) row \(index) keycap height")
                    }
                }
                let model = Fixtures.commandPanel()
                let base = Rig.rest(model)
                base.model.highlighted = 6
                let sizes = (0..<3).map { (index: Int) -> NSSize in Rig.parts(base, index).keycap?.size ?? .zero }
                Rig.each(model, from: 0, to: 1) { view, step in
                    for index in 0..<3 {
                        guard let keycap = Rig.parts(view, index).keycap else { continue }
                        Check.near(keycap.width, view.magnifyScale(index) * sizes[index].width, "step \(step) row \(index) keycap width")
                        Check.near(keycap.height, view.magnifyScale(index) * sizes[index].height, "step \(step) row \(index) keycap height")
                    }
                }
            }

            static func unscaled() {
                for (name, model) in panels {
                    let view = Rig.rest(model)
                    let count = model.rows.count
                    for index in 0..<count {
                        view.model.highlighted = Rig.far(index, count)
                        let resting = Rig.parts(view, index)
                        view.model.highlighted = index
                        let peak = Rig.parts(view, index)
                        let label = "\(name) row \(index)"
                        Check.near(peak.scale, 1.12, "\(label) scale when selected")
                        if let before = resting.description, let after = peak.description {
                            Check.near(after.width, before.width, "\(label) description width")
                            Check.near(after.height, before.height, "\(label) description height")
                            Check.near(before.minX - resting.primary.maxX, after.minX - peak.primary.maxX, "\(label) gap after the primary text")
                        } else {
                            Check.expect((resting.description == nil) == (peak.description == nil), "\(label) description present only at some selections")
                        }
                        if let before = resting.action, let after = peak.action { Check.same(after, before, "\(label) action area") }
                    }
                }
            }

            static func highlight() {
                for (name, model) in panels + [("horizontal", Fixtures.horizontalPanel())] {
                    let view = Rig.rest(model)
                    Check.expect(view.selectionFrame == nil, "\(name) selectionFrame without a highlighted row: expected nil, saw \(String(describing: view.selectionFrame))")
                    for index in 0..<model.rows.count {
                        view.model.highlighted = index
                        Check.near(view.magnifyScale(index), 1.12, "\(name) row \(index) scale when selected")
                        guard let selection = view.selectionFrame, let frame = view.rowFrame(index) else {
                            Check.expect(false, "\(name) row \(index): no selectionFrame or rowFrame")
                            continue
                        }
                        Check.same(selection, frame, "\(name) selectionFrame at rest vs rowFrame(\(index))")
                    }
                }
                let model = Fixtures.commandPanel()
                let still = Rig.shown(model, selected: 3, reduceMotion: true)
                Rig.select(still, model, 5)
                Check.same(still.view.selectionFrame ?? .zero, still.view.rowFrame(5) ?? .zero, "selectionFrame at once with Reduce Motion")
                for (from, to) in [(0, 1), (0, 5), (5, 2)] {
                    Rig.each(model, from: from, to: to, steps: 16) { view, step in
                        guard let selection = view.selectionFrame, let a = view.rowFrame(from), let b = view.rowFrame(to) else {
                            Check.expect(false, "step \(step): no selectionFrame")
                            return
                        }
                        Check.near(selection.width, a.width, "\(from)->\(to) step \(step) selection width")
                        Check.expect(selection.height <= max(a.height, b.height) + 0.5, "\(from)->\(to) step \(step) selection height \(selection.height) grew past \(max(a.height, b.height))")
                        Check.inside(selection, a.union(b), "\(from)->\(to) step \(step) selection within the two rows")
                    }
                }
            }

            static func heights() {
                for (name, model) in panels + [("horizontal", Fixtures.horizontalPanel())] {
                    let view = Rig.rest(model)
                    let count = model.rows.count
                    let plain = (0..<count).map { view.rowFrame($0) ?? .zero }
                    for selected in 0..<count {
                        view.model.highlighted = selected
                        Check.near(view.magnifyScale(selected), 1.12, "\(name) row \(selected) scale when selected")
                        for index in 0..<count {
                            Check.same(view.rowFrame(index) ?? .zero, plain[index], "\(name) row \(index) frame with row \(selected) selected vs none")
                        }
                    }
                }
                let model = Fixtures.commandPanel()
                let plain = (0..<7).map { Rig.rest(model).rowFrame($0) ?? .zero }
                Rig.each(model, from: 0, to: 6, steps: 16) { view, step in
                    for index in 0..<7 {
                        Check.same(view.rowFrame(index) ?? .zero, plain[index], "step \(step) row \(index) frame mid-animation vs none selected")
                    }
                }
            }

            static func truncation() {
                let model = Fixtures.longCommandPanel()
                let view = Rig.rest(model)
                let comment = model.rows[1].comment
                var drawn: [String] = []
                for selected in 0..<3 {
                    view.model.highlighted = selected
                    let long = Rig.parts(view, 1)
                    let text = long.descriptionText ?? ""
                    drawn.append(text)
                    Check.expect(text.hasSuffix("…"), "selected \(selected): long description should end with an ellipsis, saw \(text)")
                    Check.expect(text.count < comment.count, "selected \(selected): long description was not shortened")
                    Check.expect(long.primary.width / long.scale >= naturalWidth(model.rows[1]) - 1, "selected \(selected) primary text cut")
                    if let description = long.description, let action = long.action {
                        Check.expect(action.minX - description.maxX >= 12, "selected \(selected) gap to the action: expected at least 12, saw \(action.minX - description.maxX)")
                    }
                    if let description = long.description {
                        Check.expect(description.maxX - long.primary.minX <= 520.5, "selected \(selected) text area \(description.maxX - long.primary.minX) is over 520")
                    }
                    for index in [0, 2] {
                        Check.expect(Rig.parts(view, index).descriptionText == model.rows[index].comment, "short row \(index) must keep its whole description")
                    }
                }
                Check.expect(Set(drawn).count == 1, "the drawn description must be the same at every selection, saw \(drawn)")
                let panel = Rig.shown(model, selected: 0)
                Rig.select(panel, model, 2)
                for step in 0...12 {
                    Check.expect(Rig.parts(panel.view, 1).descriptionText == drawn[0], "mid-animation step \(step) description changed")
                    fakeNow += 0.01
                }
            }

            static func sameText() {
                let model = Fixtures.commandPanel()
                let view = Rig.rest(model)
                for selected in 0..<7 {
                    view.model.highlighted = selected
                    for index in 0..<7 {
                        Check.expect(Rig.parts(view, index).descriptionText == model.rows[index].comment,
                                     "row \(index) with row \(selected) selected: expected \(model.rows[index].comment), saw \(String(describing: Rig.parts(view, index).descriptionText))")
                    }
                }
            }
        }

        """#
}
