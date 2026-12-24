import Foundation
import Testing

@Suite(.serialized)
struct DockMagnifySecondLineTests {
    @Test func theSecondLineKeepsTwoPointsFromTheMagnifiedFirstLineAtEveryScale() throws {
        try DockMagnifySecondLineChild.child.run("gap")
    }

    @Test func theSecondLineGrowsWithItsRowWhileTheRowsFrameStays() throws {
        try DockMagnifySecondLineChild.child.run("fixed")
    }

    @Test func aRowWithoutASecondLineReportsNone() throws {
        try DockMagnifySecondLineChild.child.run("none")
    }
}

private enum DockMagnifySecondLineChild {
    static let child = DockMagnifyChild(name: "secondline", scenarios: [
        ("gap", "Second.gap()"), ("fixed", "Second.fixed()"), ("none", "Second.none()")], body: body)

    static let body = #"""
        @MainActor enum Second {
            static let model = Fixtures.twoLinePanel()

            static func line(_ view: CandidateView, _ index: Int) -> NSRect {
                guard let line = view.magnifiedParts(index)?.secondLine else {
                    Check.expect(false, "row \(index) has a second line in the model but magnifiedParts(\(index)).secondLine is nil")
                    return .zero
                }
                return line
            }

            static func gap() {
                func check(_ view: CandidateView, _ label: String) {
                    for index in 0..<model.rows.count {
                        let parts = Rig.parts(view, index)
                        let second = line(view, index)
                        Check.expect(second.minY - parts.primary.maxY >= 2 - 0.01,
                                     "\(label) row \(index): second line minY - primary maxY expected at least 2, saw \(second.minY - parts.primary.maxY) (scale \(parts.scale))")
                        if let frame = view.rowFrame(index) { Check.inside(second, Check.band(frame, parts.scale, in: view.bounds), "\(label) row \(index) second line") }
                    }
                }
                let view = Rig.rest(model)
                check(view, "with nothing highlighted")
                for selected in 0..<model.rows.count {
                    view.model.highlighted = selected
                    check(view, "with row \(selected) selected")
                }
                for (from, to) in [(0, 1), (0, 3), (3, 1)] {
                    Rig.each(model, from: from, to: to, steps: 16) { moving, step in check(moving, "step \(step) of \(from)->\(to)") }
                }
            }

            static func fixed() {
                let view = Rig.rest(model)
                let count = model.rows.count
                let plain = (0..<count).map { line(view, $0) }
                let frames = (0..<count).map { view.rowFrame($0) ?? .zero }
                func check(_ view: CandidateView, _ label: String) {
                    for index in 0..<count {
                        let seen = line(view, index), s = view.magnifyScale(index), middle = frames[index].midY
                        Check.near(seen.width, s * plain[index].width, "\(label) row \(index) second line width", tolerance: 1)
                        Check.near(seen.height, s * plain[index].height, "\(label) row \(index) second line height")
                        Check.near(seen.midY - middle, s * (plain[index].midY - middle), "\(label) row \(index) second line from the row's middle")
                        Check.same(view.rowFrame(index) ?? .zero, frames[index], "\(label) row \(index) frame vs none")
                    }
                }
                for selected in 0..<count {
                    view.model.highlighted = selected
                    check(view, "with row \(selected) selected")
                }
                for (from, to) in [(0, 1), (0, 3), (3, 1)] {
                    Rig.each(model, from: from, to: to, steps: 16) { moving, step in check(moving, "step \(step) of \(from)->\(to)") }
                }
            }

            static func none() {
                let view = Rig.rest(Fixtures.commandPanel())
                for selected in 0..<7 {
                    view.model.highlighted = selected
                    for index in 0..<7 {
                        Check.expect(Rig.parts(view, index).secondLine == nil, "command row \(index) has no second line, saw \(String(describing: Rig.parts(view, index).secondLine))")
                    }
                }
            }
        }

        """#
}
