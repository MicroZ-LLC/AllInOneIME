import Foundation
import Testing

@Suite(.serialized)
struct DockMagnifyLayoutTests {
    @Test func everyRowFitsInItsGrownBackgroundAtPeakWithTwelvePointsBetweenDescriptionAndAction() throws {
        try DockMagnifyLayoutChild.child.run("reserved")
    }

    @Test func thePanelNeverChangesSizeWhateverIsSelectedOrWhereTheFocusIs() throws {
        try DockMagnifyLayoutChild.child.run("steady")
    }

    @Test func rowsOfTheSameScaleShareThePrimaryTextsLeftEdgeAtEverySelectionAndMidAnimation() throws {
        try DockMagnifyLayoutChild.child.run("leftEdge")
    }

    @Test func theBaselineKeepsItsScaledDistanceFromTheRowsMiddle() throws {
        try DockMagnifyLayoutChild.child.run("anchored")
    }

    @Test func theNumberKeycapGrowsWithItsRow() throws {
        try DockMagnifyLayoutChild.child.run("keycap")
    }

    @Test func theDescriptionAndTheActionGrowWithTheirRow() throws {
        try DockMagnifyLayoutChild.child.run("unscaled")
    }

    @Test func theSelectionHighlightGrowsWithItsRowOnTheNewRowAtOnce() throws {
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

    @Test func theDescriptionFollowsThePrimaryTextByItsScaledDistanceWhateverTheWeight() throws {
        try DockMagnifyLayoutChild.child.run("descriptionStart")
    }

    @Test func theNewRowIsDrawnInMediumWeightFromTheInstantOfTheKeyAndTheOldRowInRegular() throws {
        try DockMagnifyLayoutChild.child.run("weights")
    }

    @Test func everyRowsTextAndKeycapStayInsideItsOwnGrownRowAtEveryStepOfEveryMove() throws {
        try DockMagnifyLayoutChild.child.run("insideOwnRow")
    }

    @Test func aOneLineRowWithANumberKeycapIsThirtyPointsTall() throws {
        try DockMagnifyLayoutChild.child.run("rowHeight")
    }

    @Test func aLongLatinPrimaryTextFitsAtPeakInMediumWeightWithTheRoomBeforeTheActionArea() throws {
        try DockMagnifyLayoutChild.child.run("latin")
    }
}

private enum DockMagnifyLayoutChild {
    static let child = DockMagnifyChild(name: "layout", scenarios: [
        ("reserved", "Layout.reserved()"), ("steady", "Layout.steady()"), ("leftEdge", "Layout.leftEdge()"),
        ("anchored", "Layout.anchored()"), ("keycap", "Layout.keycap()"), ("unscaled", "Layout.unscaled()"),
        ("highlight", "Layout.highlight()"), ("heights", "Layout.heights()"), ("truncation", "Layout.truncation()"),
        ("sameText", "Layout.sameText()"), ("descriptionStart", "Layout.descriptionStart()"), ("weights", "Layout.weights()"),
        ("insideOwnRow", "Layout.insideOwnRow()"), ("rowHeight", "Layout.rowHeight()"), ("latin", "Layout.latin()")], body: body)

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
                        Check.grown(view.selectionFrame, frame, peak.scale, label)
                        let grown = view.selectionFrame ?? .zero
                        Check.inside(peak.primary, grown, "\(label) primary at peak")
                        if let description = peak.description { Check.inside(description, grown, "\(label) description") }
                        if let action = peak.action { Check.inside(action, grown, "\(label) action") }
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

            static func column(_ view: CandidateView, _ count: Int, _ label: String) {
                for index in 0..<count {
                    for other in 0..<index where abs(view.magnifyScale(index) - view.magnifyScale(other)) < 1e-6 {
                        Check.near(Rig.parts(view, index).primary.minX, Rig.parts(view, other).primary.minX,
                                   "\(label) rows \(other) and \(index) at the same scale: primary minX")
                    }
                }
            }

            static func leftEdge() {
                for (name, model) in panels {
                    let view = Rig.rest(model)
                    for selected in 0..<model.rows.count {
                        view.model.highlighted = selected
                        Check.near(view.magnifyScale(selected), 1.12, "\(name) row \(selected) scale when selected")
                        column(view, model.rows.count, "\(name) selected \(selected)")
                    }
                }
                Rig.each(Fixtures.commandPanel(), from: 0, to: 4) { view, step in column(view, 7, "step \(step)") }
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
                        let middle = view.rowFrame(index)?.midY ?? 0
                        Check.near(peak.scale, 1.12, "\(name) row \(index) scale when selected")
                        Check.near(peak.baseline - middle, 1.12 * (resting.baseline - middle), "\(name) row \(index) baseline from the row's middle at 1.12 vs 1")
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
                        let middle = view.rowFrame(index)?.midY ?? 0
                        Check.near(after.midY - middle, 1.12 * (before.midY - middle), "\(name) row \(index) keycap midY from the row's middle")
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
                            Check.near(after.width, 1.12 * before.width, "\(label) description width", tolerance: 1)
                            Check.near(after.height, 1.12 * before.height, "\(label) description height")
                        } else {
                            Check.expect((resting.description == nil) == (peak.description == nil), "\(label) description present only at some selections")
                        }
                        if let before = resting.action, let after = peak.action {
                            Check.near(after.width, 1.12 * before.width, "\(label) action width")
                            Check.near(after.height, 1.12 * before.height, "\(label) action height")
                        }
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
                        let label = "\(name) selectionFrame at rest on row \(index)"
                        if model.horizontal { Check.cell(view.selectionFrame, view.rowFrame(index), 1.12, label) }
                        else { Check.grown(view.selectionFrame, view.rowFrame(index), 1.12, label) }
                    }
                }
                let model = Fixtures.commandPanel()
                let still = Rig.shown(model, selected: 3, reduceMotion: true)
                Rig.select(still, model, 5)
                Check.grown(still.view.selectionFrame, still.view.rowFrame(5), 1.12, "selectionFrame at once with Reduce Motion")
                for (from, to) in [(0, 1), (0, 5), (5, 2)] {
                    Rig.each(model, from: from, to: to, steps: 16) { view, step in
                        Check.grown(view.selectionFrame, view.rowFrame(to), view.magnifyScale(to), "\(from)->\(to) step \(step) (the highlight moves at once)")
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
                        let area = (description.maxX - long.primary.minX) / long.scale
                        Check.expect(area <= 520.5, "selected \(selected) text area \(area) at scale 1 is over 520")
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

            static func descriptionStart() {
                for (name, model) in panels {
                    let count = model.rows.count
                    let rest = Rig.rest(model)
                    let offsets = (0..<count).map { index -> CGFloat? in
                        let parts = Rig.parts(rest, index)
                        return parts.description.map { $0.minX - parts.primary.minX }
                    }
                    func check(_ view: CandidateView, _ label: String) {
                        for index in 0..<count {
                            let parts = Rig.parts(view, index)
                            guard let description = parts.description, let offset = offsets[index] else { continue }
                            Check.near(description.minX - parts.primary.minX, parts.scale * offset,
                                       "\(name) row \(index) primary to description \(label)", tolerance: 1)
                            Check.expect(description.minX >= parts.primary.maxX + 5 * parts.scale - 1,
                                         "\(name) row \(index) description overlaps the primary text \(label)")
                        }
                    }
                    check(rest, "with nothing highlighted")
                    let view = Rig.rest(model)
                    for selected in 0..<count {
                        view.model.highlighted = selected
                        check(view, "with row \(selected) selected")
                    }
                    for (from, to) in [(0, 1), (0, count - 1), (count - 1, 1)] {
                        Rig.each(model, from: from, to: to, steps: 16) { moving, step in check(moving, "at step \(step) of \(from)->\(to)") }
                    }
                }
            }

            static func weights() {
                let model = Fixtures.commandPanel()
                func check(_ view: CandidateView, _ highlighted: Int?, _ label: String) {
                    for index in 0..<7 {
                        let medium = index == highlighted
                        let expected = view.magnifyScale(index) * Fixtures.width(model.rows[index], selected: medium)
                        Check.near(Rig.parts(view, index).primary.width, expected,
                                   "\(label) row \(index) primary width (\(medium ? "medium" : "regular") weight at scale \(view.magnifyScale(index)))", tolerance: 0.5)
                    }
                }
                let keyed = Rig.shown(model, selected: 0)
                Rig.select(keyed, model, 1)
                Check.near(keyed.view.magnifyScale(1), 1.06, "row 1 scale at the instant of the key", tolerance: 1e-3)
                check(keyed.view, 1, "at the instant of the key")
                for (from, to) in [(0, 1), (0, 5), (5, 2)] {
                    Rig.each(model, from: from, to: to, steps: 16) { view, step in check(view, to, "\(from)->\(to) step \(step)") }
                }
                let view = Rig.rest(model)
                check(view, nil, "with nothing highlighted")
                for selected in 0..<7 {
                    view.model.highlighted = selected
                    check(view, selected, "at rest with row \(selected) selected")
                }
            }

            static func insideOwnRow() {
                for (name, model) in panels + [("horizontal", Fixtures.horizontalPanel())] {
                    let last = model.rows.count - 1
                    for (from, to) in [(0, 1), (0, last), (last, 1)] {
                        Rig.each(model, from: from, to: to, steps: 16) { view, step in
                            for index in 0...last {
                                guard let resting = view.rowFrame(index) else { continue }
                                let parts = Rig.parts(view, index)
                                let frame = model.horizontal ? resting : Check.band(resting, view.magnifyScale(index), in: view.bounds)
                                Check.inside(parts.primary, frame, "\(name) \(from)->\(to) step \(step) row \(index) primary")
                                if let keycap = parts.keycap { Check.inside(keycap, frame, "\(name) \(from)->\(to) step \(step) row \(index) keycap") }
                            }
                            let label = "\(name) \(from)->\(to) step \(step) selectionFrame on row \(to)"
                            if model.horizontal { Check.cell(view.selectionFrame, view.rowFrame(to), view.magnifyScale(to), label) }
                            else { Check.grown(view.selectionFrame, view.rowFrame(to), view.magnifyScale(to), label) }
                        }
                    }
                }
            }

            static func rowHeight() {
                for (name, model) in [("command", Fixtures.commandPanel()), ("candidate", Fixtures.candidatePanel())] {
                    let view = Rig.rest(model)
                    for selected in [nil] + Array(0..<model.rows.count).map { Optional($0) } {
                        view.model.highlighted = selected
                        for index in 0..<model.rows.count {
                            Check.near(view.rowFrame(index)?.height ?? -1, 30, "\(name) row \(index) height with \(String(describing: selected)) selected", tolerance: 0.5)
                        }
                    }
                }
            }

            static func latin() {
                let words = ["Reorganize", "the", "quarterly", "planning", "documents", "before", "reviewing", "everything"]
                var text = ""
                var next = 0
                while NSAttributedString(string: text, attributes: [.font: CandidateView.Fonts.text(for: .candidate)]).size().width < 340 {
                    text += (text.isEmpty ? "" : " ") + words[next % words.count]
                    next += 1
                }
                for withAction in [false, true] {
                    let action: String? = withAction ? "Run" : nil
                    let rows = [PanelModel.Row(label: "1", text: text, kind: .candidate, action: action),
                                PanelModel.Row(label: "2", text: "ok", kind: .candidate, action: action)]
                    let label = withAction ? "with an action area" : "without an action area"
                    Check.expect(Fixtures.width(rows[0], selected: true) > Fixtures.width(rows[0], selected: false) + 2,
                                 "fixture: the medium weight must be visibly wider than the regular one")
                    let view = Rig.rest(PanelModel(rows: rows))
                    var sizes: [NSSize] = []
                    for selected in [nil, 0, 1] {
                        view.model.highlighted = selected
                        sizes.append(view.contentSize)
                    }
                    for size in sizes { Check.expect(size == sizes[0], "\(label): contentSize must not change with the selection, saw \(sizes)") }
                    view.model.highlighted = 0
                    let parts = Rig.parts(view, 0)
                    guard let frame = view.rowFrame(0) else { continue }
                    Check.near(parts.scale, 1.12, "\(label): scale of the selected row")
                    Check.grown(view.selectionFrame, frame, 1.12, label)
                    let edge = (view.selectionFrame ?? .zero).maxX
                    Check.expect(parts.primary.maxX <= edge - 8 + 0.5,
                                 "\(label): primary.maxX expected at most \(edge - 8) (row inset 8), saw \(parts.primary.maxX)")
                    if withAction {
                        if let action = parts.action {
                            Check.expect(action.minX - parts.primary.maxX >= 12 - 0.5,
                                         "\(label): gap between the primary text and the action area expected at least 12, saw \(action.minX - parts.primary.maxX)")
                        } else {
                            Check.expect(false, "\(label): the selected row shows no action area")
                        }
                    }
                }
            }
        }

        """#
}
