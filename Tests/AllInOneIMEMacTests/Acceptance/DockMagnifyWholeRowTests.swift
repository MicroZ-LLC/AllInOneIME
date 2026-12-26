import Foundation
import Testing

@Suite(.serialized)
struct DockMagnifyWholeRowTests {
    @Test func theLeadingPartsOfARowGrowAsOneByTheRowsScaleAtRest() throws {
        try DockMagnifyWholeRowChild.child.run("leading")
    }

    @Test func theLeadingPartsOfARowGrowAsOneByTheRowsScaleAtEveryStepOfAMove() throws {
        try DockMagnifyWholeRowChild.child.run("leadingMoving")
    }

    @Test func theTagAndActionAreaGrowWithTheirRowAndKeepTheirScaledDistanceFromTheRightEdge() throws {
        try DockMagnifyWholeRowChild.child.run("trailing")
    }

    @Test func theSelectionBackgroundIsTheHighlightedRowGrownByItsScale() throws {
        try DockMagnifyWholeRowChild.child.run("background")
    }

    @Test func theSelectionBackgroundGrowsOnTheNewRowWhileTheFocusAnimates() throws {
        try DockMagnifyWholeRowChild.child.run("backgroundMoving")
    }

    @Test func theGrownBackgroundEnclosesItsRowsPartsAndEverythingStaysInThePanel() throws {
        try DockMagnifyWholeRowChild.child.run("enclosed")
    }

    @Test func theGrownBackgroundNeverTouchesANeighbourAndLeadingAndTrailingKeepTwelvePoints() throws {
        try DockMagnifyWholeRowChild.child.run("apart")
    }

    @Test func thePanelsSizeAndEveryRowsRestingFrameStayWithIconsAndTags() throws {
        try DockMagnifyWholeRowChild.child.run("steady")
    }

    @Test func reduceMotionShowsTheWholeGrownRowAtOnce() throws {
        try DockMagnifyWholeRowChild.child.run("reduceMotion")
    }

    @Test func theSelectedRowAtTheEdgeOfAScrolledListIsNotCut() throws {
        try DockMagnifyWholeRowChild.child.run("scrolled")
    }
}

extension DockMagnifyChild {
    static let whole = #"""
        @MainActor enum Whole {
            static let peak = CGFloat(RowMagnification.peak)

            static var tagged: PanelModel {
                var model = Fixtures.iconPanel()
                let tags = ["POLISH", "CONCISE", "FORMAL", "PLAIN"]
                for index in model.rows.indices {
                    model.rows[index].action = nil
                    model.rows[index].tag = PanelModel.Row.Tag(text: tags[index], tint: tags[index])
                }
                return model
            }

            static var iconLines: PanelModel {
                var model = Fixtures.twoLinePanel()
                for index in model.rows.indices { model.rows[index].icon = IconToken(.translate, color: .blue) }
                return model
            }

            static var panels: [(String, PanelModel)] {
                [("command", Fixtures.commandPanel()), ("candidate", Fixtures.candidatePanel()), ("long", Fixtures.longCommandPanel()),
                 ("icons", Fixtures.iconPanel()), ("tags", tagged), ("twoLine", Fixtures.twoLinePanel()), ("iconLines", iconLines)]
            }

            static func sized(_ model: PanelModel, _ selected: Int?) -> CandidateView {
                let view = Rig.rest(Rig.with(model, selected))
                view.setFrameSize(view.contentSize)
                return view
            }

            static func leading(_ view: CandidateView, _ index: Int) -> [(String, NSRect)] {
                let parts = Rig.parts(view, index)
                let all: [(String, NSRect?)] = [("keycap", parts.keycap), ("icon", Rig.icon(view, index)), ("primary", parts.primary),
                                                ("description", parts.description), ("second line", parts.secondLine)]
                return all.compactMap { name, frame in frame.map { (name, $0) } }
            }

            static func everything(_ view: CandidateView, _ index: Int) -> [(String, NSRect)] {
                leading(view, index) + (Rig.parts(view, index).action.map { [("tag or action", $0)] } ?? [])
            }

            static func extensions(_ model: PanelModel) -> (left: CGFloat, right: CGFloat) {
                let view = sized(model, 0)
                guard let selection = view.selectionFrame, let frame = view.rowFrame(0) else { return (0, 0) }
                return (frame.minX - selection.minX, selection.maxX - frame.maxX)
            }

            static func moves(_ count: Int) -> [(Int, Int)] { [(0, 1), (0, count - 1), (count - 1, 1)] }

            static func atRest(_ body: (String, PanelModel, CandidateView, Int) -> Void) {
                for (name, model) in panels {
                    let count = model.rows.count
                    for selected in Set([0, count / 2, count - 1]).sorted() {
                        body("\(name) selected \(selected)", model, sized(model, selected), selected)
                    }
                }
            }

            static func moving(_ body: (String, PanelModel, CandidateView, Int) -> Void) {
                for (name, model) in panels {
                    for (from, to) in moves(model.rows.count) {
                        Rig.each(model, from: from, to: to, steps: 12) { view, step in body("\(name) \(from)->\(to) step \(step)", model, view, to) }
                    }
                }
            }
        }

        """#
}

private enum DockMagnifyWholeRowChild {
    static let child = DockMagnifyChild(name: "wholerow", scenarios: [
        ("leading", "Row.leadingAtRest()"), ("leadingMoving", "Row.leadingMoving()"), ("trailing", "Row.trailing()"),
        ("background", "Row.background()"), ("backgroundMoving", "Row.backgroundMoving()"), ("enclosed", "Row.enclosed()"),
        ("apart", "Row.apart()"), ("steady", "Row.steady()"), ("reduceMotion", "Row.reduceMotion()"), ("scrolled", "Row.scrolled()")],
        body: DockMagnifyChild.pixels + DockMagnifyChild.whole + body)

    static let body = #"""
        @MainActor enum Row {
            static func leading(_ label: String, _ model: PanelModel, _ view: CandidateView) {
                let rest = Whole.sized(model, nil)
                for index in model.rows.indices {
                    let tag = "\(label) row \(index)", s = view.magnifyScale(index)
                    guard let frame = view.rowFrame(index), let still = rest.rowFrame(index) else { continue }
                    let shown = Whole.leading(view, index), plain = Whole.leading(rest, index)
                    Check.expect(shown.map(\.0) == plain.map(\.0), "\(tag): parts \(shown.map(\.0)), at rest \(plain.map(\.0))")
                    guard shown.map(\.0) == plain.map(\.0) else { continue }
                    for ((name, part), (_, before)) in zip(shown, plain) {
                        let width = name == "primary"
                            ? Fixtures.width(model.rows[index], selected: index == view.model.highlighted) : before.width
                        Check.near(part.width, s * width, "\(tag) \(name) width at scale \(s)", tolerance: 1)
                        Check.near(part.height, s * before.height, "\(tag) \(name) height at scale \(s)", tolerance: 0.75)
                        Check.near(part.midY - frame.midY, s * (before.midY - still.midY), "\(tag) \(name) offset from the row's middle", tolerance: 0.75)
                    }
                    distances(tag, s, shown, plain)
                    let baseline = Rig.parts(view, index).baseline - frame.midY, before = Rig.parts(rest, index).baseline - still.midY
                    Check.near(baseline, s * before, "\(tag) baseline from the row's middle", tolerance: 0.75)
                }
            }

            static func distances(_ tag: String, _ s: CGFloat, _ shown: [(String, NSRect)], _ plain: [(String, NSRect)]) {
                func find(_ list: [(String, NSRect)], _ name: String) -> NSRect? { list.first { $0.0 == name }?.1 }
                func pair(_ a: String, _ b: String, _ what: String, _ measure: (NSRect, NSRect) -> CGFloat) {
                    guard let x = find(shown, a), let y = find(shown, b), let u = find(plain, a), let v = find(plain, b) else { return }
                    Check.near(measure(x, y), s * measure(u, v), "\(tag) \(what) at scale \(s)", tolerance: 0.9)
                }
                pair("keycap", "icon", "keycap to icon") { $1.minX - $0.maxX }
                pair("icon", "primary", "icon to primary") { $1.minX - $0.maxX }
                pair("keycap", "primary", "keycap to primary") { $1.minX - $0.maxX }
                pair("keycap", "primary", "keycap and primary centres") { $1.midY - $0.midY }
                pair("primary", "description", "primary's left edge to description's") { $1.minX - $0.minX }
                pair("primary", "second line", "primary's left edge to the second line's") { $1.minX - $0.minX }
                pair("primary", "second line", "primary's top to the second line's") { $1.minY - $0.minY }
            }

            static func leadingAtRest() {
                Whole.atRest { label, model, view, selected in
                    Check.near(view.magnifyScale(selected), 1.12, "\(label): scale of the selected row", tolerance: 1e-3)
                    leading(label, model, view)
                }
            }

            static func leadingMoving() {
                Whole.moving { label, model, view, _ in leading(label, model, view) }
            }

            static func trailing(_ label: String, _ model: PanelModel, _ view: CandidateView, _ reach: CGFloat) {
                let rest = Whole.sized(model, nil)
                for index in model.rows.indices {
                    guard let frame = view.rowFrame(index), let still = rest.rowFrame(index), let before = Rig.parts(rest, index).action else { continue }
                    let tag = "\(label) row \(index)", s = view.magnifyScale(index)
                    guard let area = Rig.parts(view, index).action else {
                        Check.expect(false, "\(tag): no tag or action area")
                        continue
                    }
                    Check.near(area.width, s * before.width, "\(tag) tag/action width at scale \(s)", tolerance: 0.75)
                    Check.near(area.height, s * before.height, "\(tag) tag/action height at scale \(s)", tolerance: 0.75)
                    Check.near(area.midY - frame.midY, s * (before.midY - still.midY), "\(tag) tag/action offset from the row's middle", tolerance: 0.75)
                    let edge = index == view.model.highlighted ? view.selectionFrame?.maxX ?? 0 : frame.maxX + reach * (s - 1) / (Whole.peak - 1)
                    Check.near(edge - area.maxX, s * (still.maxX - before.maxX), "\(tag) tag/action to the grown background's right edge", tolerance: 0.9)
                }
            }

            static func trailing() {
                Whole.atRest { label, model, view, _ in trailing(label, model, view, Whole.extensions(model).right) }
                for (name, model) in [("command", Fixtures.commandPanel()), ("tags", Whole.tagged)] {
                    let reach = Whole.extensions(model).right
                    for (from, to) in Whole.moves(model.rows.count) {
                        Rig.each(model, from: from, to: to, steps: 12) { view, step in trailing("\(name) \(from)->\(to) step \(step)", model, view, reach) }
                    }
                }
            }

            static func grown(_ label: String, _ view: CandidateView, _ index: Int, _ reach: (left: CGFloat, right: CGFloat)) {
                guard let selection = view.selectionFrame, let frame = view.rowFrame(index) else {
                    Check.expect(false, "\(label): no selectionFrame or rowFrame(\(index))")
                    return
                }
                let s = view.magnifyScale(index), share = (s - 1) / (Whole.peak - 1)
                Check.near(selection.height, s * frame.height, "\(label): selection height at scale \(s)")
                Check.near(selection.midY, frame.midY, "\(label): selection midY vs the resting row's")
                Check.expect(selection.width >= frame.width - 0.5, "\(label): selection \(selection.width) is narrower than the row \(frame.width)")
                Check.near(frame.minX - selection.minX, reach.left * share, "\(label): reach into the left padding at scale \(s)")
                Check.near(selection.maxX - frame.maxX, reach.right * share, "\(label): reach into the right padding at scale \(s)")
                Check.expect(selection.minX >= view.bounds.minX + 1 - 0.01 && selection.maxX <= view.bounds.maxX - 1 + 0.01
                             && selection.minY >= view.bounds.minY + 1 - 0.01 && selection.maxY <= view.bounds.maxY - 1 + 0.01,
                             "\(label): selection \(selection) is not 1 pt inside the panel \(view.bounds)")
            }

            static func background() {
                Whole.atRest { label, model, view, selected in
                    let reach = Whole.extensions(model)
                    Check.expect(reach.left >= 0.9 && reach.right >= 0.9, "\(label): the background at peak reaches \(reach) into the padding, expected a few points")
                    grown(label, view, selected, reach)
                }
            }

            static func backgroundMoving() {
                for (name, model) in Whole.panels {
                    let reach = Whole.extensions(model)
                    for (from, to) in Whole.moves(model.rows.count) {
                        let panel = Rig.shown(model, selected: from)
                        Rig.select(panel, model, to)
                        var first: CGFloat = 0, last: CGFloat = 0
                        for step in 0...12 {
                            grown("\(name) \(from)->\(to) step \(step)", panel.view, to, reach)
                            last = panel.view.selectionFrame?.height ?? 0
                            if step == 0 { first = last }
                            fakeNow += 0.01
                        }
                        Check.expect(last > first + 0.5, "\(name) \(from)->\(to): the background should grow during the move, \(first) to \(last)")
                    }
                }
            }

            static func enclosed() {
                func check(_ label: String, _ model: PanelModel, _ view: CandidateView, _ selected: Int) {
                    guard let selection = view.selectionFrame, let frame = view.rowFrame(selected) else {
                        Check.expect(false, "\(label): no selectionFrame")
                        return
                    }
                    Check.near(selection.height, view.magnifyScale(selected) * frame.height, "\(label): selection height")
                    for (name, part) in Whole.everything(view, selected) { Check.inside(part, selection, "\(label) \(name) in the grown background") }
                    for index in model.rows.indices {
                        for (name, part) in Whole.everything(view, index) { Check.inside(part, view.bounds, "\(label) row \(index) \(name) in the panel") }
                    }
                    Check.inside(selection, view.bounds, "\(label) background in the panel")
                }
                Whole.atRest(check)
                Whole.moving(check)
            }

            static func apart() {
                func check(_ label: String, _ model: PanelModel, _ view: CandidateView, _ selected: Int) {
                    guard let selection = view.selectionFrame, let frame = view.rowFrame(selected) else { return }
                    Check.near(selection.height, view.magnifyScale(selected) * frame.height, "\(label): selection height")
                    for index in [selected - 1, selected + 1] where model.rows.indices.contains(index) {
                        for (name, part) in Whole.leading(view, index) {
                            Check.expect(!selection.intersects(part), "\(label): background \(selection) touches row \(index)'s \(name) \(part)")
                        }
                    }
                    for index in model.rows.indices {
                        guard let area = Rig.parts(view, index).action else { continue }
                        for (name, part) in Whole.leading(view, index) where name == "primary" || name == "description" {
                            Check.expect(area.minX - part.maxX >= 12 - 0.5, "\(label) row \(index): \(name) to the tag/action \(area.minX - part.maxX), expected 12")
                        }
                    }
                }
                Whole.atRest(check)
                Whole.moving(check)
            }

            static func steady() {
                for (name, model) in [("icons", Fixtures.iconPanel()), ("tags", Whole.tagged), ("iconLines", Whole.iconLines)] {
                    let rest = Whole.sized(model, nil)
                    for (from, to) in Whole.moves(model.rows.count) {
                        Rig.each(model, from: from, to: to, steps: 12) { view, step in
                            Check.expect(view.contentSize == rest.contentSize, "\(name) step \(step): contentSize \(view.contentSize), at rest \(rest.contentSize)")
                            for index in model.rows.indices {
                                Check.same(view.rowFrame(index) ?? .zero, rest.rowFrame(index) ?? .zero, "\(name) step \(step) rowFrame(\(index))")
                                if index > 0, let above = view.rowFrame(index - 1), let row = view.rowFrame(index) {
                                    Check.near(row.minY, above.maxY, "\(name) row \(index) stacked without a gap")
                                }
                            }
                        }
                    }
                }
            }

            static func reduceMotion() {
                for (name, model) in Whole.panels {
                    let last = model.rows.count - 1
                    let panel = Rig.shown(model, selected: 0, reduceMotion: true)
                    Rig.select(panel, model, last)
                    let seen = panel.view.selectionFrame ?? .zero
                    let shown = model.rows.indices.map { Whole.everything(panel.view, $0).map(\.1) }
                    Check.near(seen.height, 1.12 * (panel.view.rowFrame(last)?.height ?? 0), "\(name): selection height at once")
                    fakeNow += 1
                    Check.same(panel.view.selectionFrame ?? .zero, seen, "\(name): selection a second later")
                    for index in model.rows.indices {
                        for (now, later) in zip(shown[index], Whole.everything(panel.view, index).map(\.1)) {
                            Check.same(now, later, "\(name) row \(index) part at once vs a second later")
                        }
                    }
                    leading("\(name) reduce motion", model, panel.view)
                }
            }

            static func scrolled() {
                let rows = (0..<20).map { PanelModel.Row(label: "\($0 % 9 + 1)", text: "word \($0)", kind: .candidate) }
                for selected in [0, 10, 19] {
                    let view = Rig.rest(Rig.with(PanelModel(rows: rows), selected))
                    view.screenHeight = 300
                    view.setFrameSize(view.contentSize)
                    view.appearance = NSAppearance(named: .aqua)
                    guard view.rowsClip != nil, let frame = view.rowFrame(selected), let other = view.rowFrame(selected == 0 ? 1 : selected - 1),
                          let shot = Snapshot(view, view.bounds, factor: 3) else {
                        Check.expect(false, "selected \(selected): the list should be scrolled and drawn")
                        continue
                    }
                    let fill = shot.pixel(atPoint: NSPoint(x: frame.midX, y: frame.minY + 1.5))
                    let plain = shot.pixel(atPoint: NSPoint(x: other.midX, y: other.midY - other.height / 2 + 3))
                    Check.expect(!Colors.close(fill, plain, tolerance: 8), "fixture: selection fill \(fill) must differ from a plain row \(plain)")
                    for (edge, y) in [("above", frame.minY - 0.9), ("below", frame.maxY + 0.9)] {
                        let seen = shot.pixel(atPoint: NSPoint(x: frame.midX, y: y))
                        Check.expect(Colors.close(seen, fill, tolerance: 6), "selected \(selected): the grown background \(edge) the row is cut: \(seen), fill \(fill)")
                    }
                }
            }
        }

        """#
}
