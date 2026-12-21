import Foundation
import Testing

@Suite(.serialized)
struct DockMagnifyAnimationTests {
    @Test func movingTheSelectionEasesOutOverAboutOneHundredAndTenMilliseconds() throws {
        try DockMagnifyAnimationChild.child.run("ease")
    }

    @Test func rowScalesFollowTheFocusAndMatchTheCurve() throws {
        try DockMagnifyAnimationChild.child.run("scales")
    }

    @Test func theHighlightMovesToTheNewRowAtOnceWhileOnlyTheScaleEases() throws {
        try DockMagnifyAnimationChild.child.run("highlight")
    }

    @Test func theNewRowGrowsFromItsPreMoveScaleToThePeakAndTheOldRowShrinksWithoutOvershoot() throws {
        try DockMagnifyAnimationChild.child.run("growth")
    }

    @Test func aKeyDuringTheAnimationRetargetsFromTheCurrentValue() throws {
        try DockMagnifyAnimationChild.child.run("retarget")
    }

    @Test func fastTypingEndsAtTheLastTargetOneDurationAfterTheLastKey() throws {
        try DockMagnifyAnimationChild.child.run("fast")
    }

    @Test func aChangedListJumpsWithoutAnimation() throws {
        try DockMagnifyAnimationChild.child.run("listChange")
    }

    @Test func reduceMotionJumpsWithTheSameStaticScales() throws {
        try DockMagnifyAnimationChild.child.run("reduceMotion")
    }

    @Test func aPanelThatIsNotShownJumps() throws {
        try DockMagnifyAnimationChild.child.run("hidden")
    }

    @Test func theInjectedClockIsTheOnlyTimeSource() throws {
        try DockMagnifyAnimationChild.child.run("clock")
    }

    @Test func withNoRowHighlightedNothingIsMagnified() throws {
        try DockMagnifyAnimationChild.child.run("none")
    }
}

private enum DockMagnifyAnimationChild {
    static let child = DockMagnifyChild(name: "animation", scenarios: [
        ("ease", "Motion.ease()"), ("scales", "Motion.scales()"), ("highlight", "Motion.highlight()"), ("growth", "Motion.growth()"),
        ("retarget", "Motion.retarget()"), ("fast", "Motion.fast()"), ("listChange", "Motion.listChange()"),
        ("reduceMotion", "Motion.reduceMotion()"), ("hidden", "Motion.hidden()"), ("clock", "Motion.clock()"),
        ("none", "Motion.none()")], body: body)

    static let body = #"""
        @MainActor enum Motion {
            static let model = Fixtures.commandPanel()

            static func focus(_ panel: CandidatePanel) -> Double { Double(panel.view.magnifyFocus ?? -99) }

            static func begin(from: Int = 0, to: Int) -> CandidatePanel {
                let panel = Rig.shown(model, selected: from)
                Check.near(CGFloat(focus(panel)), CGFloat(from), "focus before the move", tolerance: 1e-6)
                Rig.select(panel, model, to)
                return panel
            }

            static func ease() {
                let panel = begin(to: 1)
                Check.near(CGFloat(focus(panel)), 0, "focus at the instant of the key", tolerance: 1e-3)
                var previous = focus(panel)
                for step in 1...30 {
                    fakeNow = 1000 + Double(step) * 0.005
                    let seen = focus(panel)
                    Check.expect(seen <= 1 + 1e-6, "focus \(seen) passed the target 1 at \(fakeNow - 1000) s")
                    Check.expect(seen >= previous - 1e-6, "focus went back from \(previous) to \(seen) at \(fakeNow - 1000) s")
                    previous = seen
                }
                fakeNow = 1000.055
                let half = focus(panel)
                Check.expect(half > 0.5 && half < 1, "focus at half the duration expected strictly between 0.5 and 1 (ease-out), saw \(half)")
                fakeNow = 1000.11
                Check.near(CGFloat(focus(panel)), 1, "focus at 0.11 s", tolerance: 1e-6)
                fakeNow = 1001
                Check.near(CGFloat(focus(panel)), 1, "focus long after", tolerance: 1e-6)
            }

            static func scales() {
                let panel = begin(to: 1)
                let view = panel.view
                Check.near(view.magnifyScale(0), 1.12, "row 0 scale at the start", tolerance: 1e-3)
                Check.near(view.magnifyScale(1), 1.06, "row 1 scale at the start", tolerance: 1e-3)
                Check.near(view.magnifyScale(2), 1.02, "row 2 scale at the start", tolerance: 1e-3)
                Check.near(view.magnifyScale(3), 1, "row 3 scale at the start", tolerance: 1e-9)
                for step in 0...14 {
                    fakeNow = 1000 + Double(step) * 0.01
                    let focus = Double(view.magnifyFocus ?? -99)
                    for index in 0..<7 {
                        let expected = RowMagnification.scale(distance: Double(index) - focus)
                        Check.near(view.magnifyScale(index), CGFloat(expected), "step \(step) row \(index) scale at focus \(focus)", tolerance: 1e-3)
                    }
                }
                fakeNow = 1000.055
                Check.expect(view.magnifyScale(0) < 1.12 - 1e-4, "row 0 scale should have decreased at half time, saw \(view.magnifyScale(0))")
                Check.expect(view.magnifyScale(1) > 1.06 + 1e-4, "row 1 scale should have increased at half time, saw \(view.magnifyScale(1))")
                fakeNow = 1000.2
                Check.near(view.magnifyScale(1), 1.12, "row 1 scale at rest", tolerance: 1e-3)
                Check.near(view.magnifyScale(0), 1.06, "row 0 scale at rest", tolerance: 1e-3)
                Check.near(view.magnifyScale(2), 1.06, "row 2 scale at rest", tolerance: 1e-3)
                Check.near(view.magnifyScale(3), 1.02, "row 3 scale at rest", tolerance: 1e-3)
                Check.near(view.magnifyScale(4), 1, "row 4 scale at rest", tolerance: 1e-9)
                Check.near(view.magnifyScale(6), 1, "row 6 scale at rest", tolerance: 1e-9)
            }

            static func highlight() {
                let panel = begin(to: 1)
                let view = panel.view
                guard let second = view.rowFrame(1) else { return }
                for step in 0...14 {
                    fakeNow = 1000 + Double(step) * 0.01
                    guard let selection = view.selectionFrame else {
                        Check.expect(false, "step \(step): no selectionFrame")
                        continue
                    }
                    Check.same(selection, second, "step \(step) selectionFrame vs rowFrame(1) (at once, never between rows)")
                }
                let far = Rig.shown(model, selected: 0)
                Rig.select(far, model, 5)
                for step in 0...14 {
                    fakeNow = 1000 + Double(step) * 0.01
                    Check.same(far.view.selectionFrame ?? .zero, far.view.rowFrame(5) ?? .zero, "0->5 step \(step) selectionFrame vs rowFrame(5)")
                }
            }

            static func growth() {
                let panel = begin(to: 1)
                let view = panel.view
                Check.near(view.magnifyScale(1), 1.06, "row 1 scale at the instant of the key", tolerance: 1e-3)
                Check.near(view.magnifyScale(0), 1.12, "row 0 scale at the instant of the key", tolerance: 1e-3)
                var growing = view.magnifyScale(1), shrinking = view.magnifyScale(0)
                for step in 1...30 {
                    fakeNow = 1000 + Double(step) * 0.005
                    let up = view.magnifyScale(1), down = view.magnifyScale(0)
                    Check.expect(up >= growing - 1e-6, "row 1 scale went down from \(growing) to \(up) at \(Double(step) * 0.005) s")
                    Check.expect(up <= 1.12 + 1e-6, "row 1 scale \(up) overshot 1.12 at \(Double(step) * 0.005) s")
                    Check.expect(down <= shrinking + 1e-6, "row 0 scale went up from \(shrinking) to \(down) at \(Double(step) * 0.005) s")
                    Check.expect(down >= 1.06 - 1e-6, "row 0 scale \(down) undershot 1.06 at \(Double(step) * 0.005) s")
                    growing = up
                    shrinking = down
                }
                fakeNow = 1000.11
                Check.near(view.magnifyScale(1), 1.12, "row 1 scale at 0.11 s", tolerance: 1e-6)
                Check.near(view.magnifyScale(0), 1.06, "row 0 scale at 0.11 s", tolerance: 1e-6)
            }

            static func retarget() {
                let panel = begin(to: 1)
                fakeNow = 1000.05
                let before = focus(panel)
                Check.expect(before > 0 && before < 1, "focus at 50 ms expected strictly between 0 and 1, saw \(before)")
                Rig.select(panel, model, 2)
                Check.near(CGFloat(focus(panel)), CGFloat(before), "focus right after the retarget (no jump)", tolerance: 1e-6)
                var previous = before
                for step in 1...30 {
                    fakeNow = 1000.05 + Double(step) * 0.005
                    let seen = focus(panel)
                    Check.expect(seen >= previous - 1e-6, "focus went back from \(previous) to \(seen) at +\(Double(step) * 0.005) s")
                    Check.expect(seen >= before - 1e-6, "focus \(seen) went below its value \(before) at the retarget")
                    Check.expect(seen <= 2 + 1e-6, "focus \(seen) passed the target 2")
                    previous = seen
                }
                fakeNow = 1000.05 + 0.055
                Check.expect(focus(panel) < 2 - 1e-3, "focus must still be on its way to 2 at +55 ms, saw \(focus(panel))")
                fakeNow = 1000.05 + 0.11
                Check.near(CGFloat(focus(panel)), 2, "focus 0.11 s after the retarget", tolerance: 1e-6)
            }

            static func fast() {
                let panel = Rig.shown(model, selected: 0)
                Rig.select(panel, model, 1)
                fakeNow += 0.01
                Rig.select(panel, model, 2)
                fakeNow += 0.01
                Rig.select(panel, model, 3)
                let lastKey = fakeNow
                fakeNow = lastKey + 0.05
                Check.expect(focus(panel) < 3 - 1e-3 && focus(panel) > 0, "focus 50 ms after the last key expected on its way to 3, saw \(focus(panel))")
                fakeNow = lastKey + 0.11
                Check.near(CGFloat(focus(panel)), 3, "focus 0.11 s after the last key", tolerance: 1e-6)
                Check.near(panel.view.magnifyScale(3), 1.12, "row 3 scale 0.11 s after the last key", tolerance: 1e-3)
            }

            static func listChange() {
                let panel = Rig.shown(Fixtures.candidatePanel(), selected: 4)
                var other = Fixtures.candidatePanel()
                other.rows = Array(other.rows.prefix(4))
                other.rows[0].text = "你们"
                Rig.select(panel, other, 0)
                Check.near(CGFloat(focus(panel)), 0, "focus at once after the candidates changed", tolerance: 1e-9)
                Check.near(panel.view.magnifyScale(0), 1.12, "row 0 scale at once", tolerance: 1e-3)
                Check.same(panel.view.selectionFrame ?? .zero, panel.view.rowFrame(0) ?? .zero, "selectionFrame at once")
                Rig.select(panel, other, 3)
                fakeNow += 0.02
                var third = other
                third.rows[3].text = "您"
                Rig.select(panel, third, 1)
                Check.near(CGFloat(focus(panel)), 1, "focus at once after another change while moving", tolerance: 1e-9)
                var horizontal = third
                horizontal.horizontal = true
                Rig.select(panel, horizontal, 2)
                Check.near(CGFloat(focus(panel)), 2, "focus at once after the layout turned horizontal", tolerance: 1e-9)
            }

            static func reduceMotion() {
                let panel = Rig.shown(model, selected: 0, reduceMotion: true)
                Rig.select(panel, model, 1)
                let view = panel.view
                Check.near(CGFloat(focus(panel)), 1, "focus at once with Reduce Motion", tolerance: 1e-9)
                let expected: [CGFloat] = [1.06, 1.12, 1.06, 1.02, 1, 1, 1]
                for index in 0..<7 {
                    Check.near(view.magnifyScale(index), expected[index], "row \(index) static scale", tolerance: 1e-3)
                }
                Check.same(view.selectionFrame ?? .zero, view.rowFrame(1) ?? .zero, "selectionFrame at once")
                Rig.select(panel, model, 5)
                fakeNow += 0.001
                Check.near(CGFloat(focus(panel)), 5, "focus at once for a long move", tolerance: 1e-9)
            }

            static func hidden() {
                fakeNow = 1000
                CandidateView.magnifyClock = { fakeNow }
                CandidateView.magnifyReducesMotion = { false }
                let panel = CandidatePanel()
                panel.view.model = Rig.with(model, 0)
                panel.view.model = Rig.with(model, 3)
                Check.near(CGFloat(focus(panel)), 3, "focus at once in a panel that is not shown", tolerance: 1e-9)
                let bare = CandidateView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
                bare.model = Rig.with(model, 1)
                bare.model = Rig.with(model, 4)
                Check.near(CGFloat(bare.magnifyFocus ?? -99), 4, "focus at once in a view without a window", tolerance: 1e-9)
            }

            static func clock() {
                let panel = begin(to: 1)
                fakeNow = 1000.04
                let first = focus(panel)
                RunLoop.current.run(until: Date().addingTimeInterval(0.3))
                Check.near(CGFloat(focus(panel)), CGFloat(first), "focus after 0.3 s of real time with a stopped clock", tolerance: 1e-9)
                Check.expect(first > 0 && first < 1, "focus at 40 ms expected strictly between 0 and 1, saw \(first)")
            }

            static func none() {
                let panel = Rig.shown(model, selected: nil)
                Check.expect(panel.view.magnifyFocus == nil, "magnifyFocus without a highlighted row: expected nil, saw \(String(describing: panel.view.magnifyFocus))")
                Check.expect(panel.view.selectionFrame == nil, "selectionFrame without a highlighted row: expected nil")
                for index in 0..<7 {
                    Check.near(panel.view.magnifyScale(index), 1, "row \(index) scale with nothing highlighted", tolerance: 1e-9)
                }
            }
        }

        """#
}
