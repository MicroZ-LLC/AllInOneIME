import Foundation
import Testing

@Suite(.serialized)
struct DockMagnifyCellsTests {
    @Test func horizontalSlotsNeverMoveOrResizeAndKeepFourPointsBetweenThem() throws {
        try DockMagnifyCellsChild.child.run("slots")
    }

    @Test func horizontalItemTextScalesAboutItsSlotsCentreInsideItsSlotAndClearOfTheKeycap() throws {
        try DockMagnifyCellsChild.child.run("centre")
    }

    @Test func horizontalItemKeycapsScaleAboutTheirSlotsCentre() throws {
        try DockMagnifyCellsChild.child.run("keycap")
    }

    @Test func horizontalSlotsStayPutMidAnimation() throws {
        try DockMagnifyCellsChild.child.run("animated")
    }

    @Test func theHorizontalHighlightIsOnTheNewItemAtOnceAndNothingLeavesItsSlot() throws {
        try DockMagnifyCellsChild.child.run("atOnce")
    }

    @Test func aTwoLineRowGrowsBothLinesAndKeepsItsRestingFrame() throws {
        try DockMagnifyCellsChild.child.run("twoLine")
    }
}

private enum DockMagnifyCellsChild {
    static let child = DockMagnifyChild(name: "cells", scenarios: [
        ("slots", "Cells.slots()"), ("centre", "Cells.centre()"), ("keycap", "Cells.keycap()"),
        ("animated", "Cells.animated()"), ("atOnce", "Cells.atOnce()"), ("twoLine", "Cells.twoLine()")], body: body)

    static let body = #"""
        @MainActor enum Cells {
            static let model = Fixtures.horizontalPanel()

            static func slots() {
                let view = Rig.rest(model)
                let count = model.rows.count
                let plain = (0..<count).map { view.rowFrame($0) ?? .zero }
                for selected in 0..<count {
                    view.model.highlighted = selected
                    for index in 0..<count {
                        Check.same(view.rowFrame(index) ?? .zero, plain[index], "slot \(index) with item \(selected) selected vs none")
                    }
                }
                for index in 1..<count where abs(plain[index].minY - plain[index - 1].minY) < 1 {
                    let gap = plain[index].minX - plain[index - 1].maxX
                    Check.expect(gap >= 4, "gap between slot \(index - 1) and \(index): expected at least 4, saw \(gap)")
                }
            }

            static func centre() {
                let view = Rig.rest(model)
                let count = model.rows.count
                for index in 0..<count {
                    view.model.highlighted = Rig.far(index, count)
                    let resting = Rig.parts(view, index)
                    view.model.highlighted = index
                    let peak = Rig.parts(view, index)
                    guard let slot = view.rowFrame(index) else { continue }
                    Check.near(peak.scale, 1.12, "item \(index) scale when selected")
                    Check.near(peak.primary.midX - slot.midX, 1.12 * (resting.primary.midX - slot.midX), "item \(index) text from its slot's centre")
                    Check.inside(peak.primary, slot, "item \(index) text at peak inside its slot")
                    if let keycap = peak.keycap {
                        Check.expect(peak.primary.minX >= keycap.maxX, "item \(index) text at peak (minX \(peak.primary.minX)) overlaps its keycap (maxX \(keycap.maxX))")
                    }
                    for other in 0..<count where other != index {
                        let neighbour = Rig.parts(view, other)
                        view.model.highlighted = Rig.far(other, count)
                        let alone = Rig.parts(view, other)
                        view.model.highlighted = index
                        let middle = view.rowFrame(other)?.midX ?? 0
                        Check.near(neighbour.primary.midX - middle, neighbour.scale * (alone.primary.midX - middle),
                                   "item \(other) text from its slot's centre while item \(index) is selected")
                    }
                }
            }

            static func keycap() {
                let view = Rig.rest(model)
                let count = model.rows.count
                for index in 0..<count {
                    view.model.highlighted = Rig.far(index, count)
                    let resting = Rig.parts(view, index)
                    view.model.highlighted = index
                    let peak = Rig.parts(view, index)
                    guard let before = resting.keycap, let after = peak.keycap else {
                        Check.expect(false, "item \(index) has no keycap")
                        continue
                    }
                    let slot = view.rowFrame(index) ?? .zero
                    Check.near(after.midX - slot.midX, 1.12 * (before.midX - slot.midX), "item \(index) keycap x from its slot's centre")
                    Check.near(after.midY - slot.midY, 1.12 * (before.midY - slot.midY), "item \(index) keycap y from its slot's centre")
                    Check.near(after.width, 1.12 * before.width, "item \(index) keycap width")
                    Check.near(after.height, 1.12 * before.height, "item \(index) keycap height")
                }
            }

            static func animated() {
                let plain = (0..<model.rows.count).map { Rig.rest(model).rowFrame($0) ?? .zero }
                let base = Rig.rest(model)
                base.model.highlighted = model.rows.count - 1
                let centres = (0..<2).map { Rig.parts(base, $0).primary.midX - plain[$0].midX }
                Rig.each(model, from: 0, to: 1) { view, step in
                    for index in plain.indices {
                        Check.same(view.rowFrame(index) ?? .zero, plain[index], "step \(step) slot \(index)")
                    }
                    for index in 0..<2 {
                        let parts = Rig.parts(view, index)
                        Check.near(parts.primary.midX - plain[index].midX, parts.scale * centres[index], "step \(step) item \(index) text from its slot's centre")
                        if let slot = view.rowFrame(index) { Check.inside(parts.primary, slot, "step \(step) item \(index) text inside slot") }
                    }
                }
            }

            static func atOnce() {
                let count = model.rows.count
                for (from, to) in [(0, 1), (0, count - 1), (count - 1, 2)] {
                    Rig.each(model, from: from, to: to, steps: 16) { view, step in
                        Check.cell(view.selectionFrame, view.rowFrame(to), view.magnifyScale(to), "\(from)->\(to) step \(step) selectionFrame on slot \(to)")
                        for index in 0..<count {
                            guard let slot = view.rowFrame(index) else { continue }
                            let parts = Rig.parts(view, index)
                            Check.inside(parts.primary, slot, "\(from)->\(to) step \(step) item \(index) text inside its slot")
                            if let keycap = parts.keycap { Check.inside(keycap, slot, "\(from)->\(to) step \(step) item \(index) keycap inside its slot") }
                        }
                    }
                }
            }

            static func twoLine() {
                let panel = Fixtures.twoLinePanel()
                let view = Rig.rest(panel)
                let count = panel.rows.count
                let plain = (0..<count).map { view.rowFrame($0) ?? .zero }
                for index in 0..<count {
                    view.model.highlighted = Rig.far(index, count)
                    let resting = Rig.parts(view, index)
                    view.model.highlighted = index
                    let peak = Rig.parts(view, index)
                    Check.same(view.rowFrame(index) ?? .zero, plain[index], "row \(index) frame when selected vs none")
                    Check.near(peak.scale, 1.12, "row \(index) first-line scale")
                    Check.near(peak.primary.width, 1.12 * Fixtures.width(panel.rows[index], selected: true), "row \(index) first-line width at peak", tolerance: 1)
                    Check.near(resting.primary.width, Fixtures.width(panel.rows[index], selected: false), "row \(index) first-line width at scale 1", tolerance: 1)
                    Check.near(peak.baseline - plain[index].midY, 1.12 * (resting.baseline - plain[index].midY), "row \(index) baseline from the row's middle")
                    Check.near(peak.secondLine?.height ?? 0, 1.12 * (resting.secondLine?.height ?? 0), "row \(index) second line height at peak")
                    Check.near(peak.secondLine?.width ?? 0, 1.12 * (resting.secondLine?.width ?? 0), "row \(index) second line width at peak", tolerance: 1)
                    Check.expect(peak.primary.height < plain[index].height, "row \(index) first line (\(peak.primary.height)) must be shorter than the two-line row (\(plain[index].height))")
                    if let frame = view.rowFrame(index) { Check.inside(peak.primary, Check.band(frame, 1.12, in: view.bounds), "row \(index) first line at peak") }
                }
            }
        }

        """#
}
