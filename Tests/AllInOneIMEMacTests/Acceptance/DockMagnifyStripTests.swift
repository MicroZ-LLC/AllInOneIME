import Foundation
import Testing

@Suite(.serialized)
struct DockMagnifyStripTests {
    @Test func eachPillsContentIsCentredInItsSlotAndScaledWithTheStripsFocus() throws {
        try DockMagnifyStripChild.child.run("content")
    }

    @Test func theStripsHighlightIsOnTheNewPillAtOnceAtEveryStep() throws {
        try DockMagnifyStripChild.child.run("highlight")
    }

    @Test func theStripsFocusEasesOutOverOneHundredAndTenMillisecondsAndRetargets() throws {
        try DockMagnifyStripChild.child.run("motion")
    }

    @Test func theStripsFocusJumpsForReduceMotionAHiddenPanelAndAChangedCandidatesString() throws {
        try DockMagnifyStripChild.child.run("jumps")
    }

    @Test func theStripAndTheRowsFollowTheirOwnHighlightsIndependently() throws {
        try DockMagnifyStripChild.child.run("independent")
    }

    @Test func withoutAStripTheStripSeamsAreEmpty() throws {
        try DockMagnifyStripChild.child.run("none")
    }
}

private enum DockMagnifyStripChild {
    static let child = DockMagnifyChild(name: "strip", scenarios: [
        ("content", "Strip.content()"), ("highlight", "Strip.highlight()"), ("motion", "Strip.motion()"),
        ("jumps", "Strip.jumps()"), ("independent", "Strip.independent()"), ("none", "Strip.none()")],
        body: DockMagnifyChild.pixels + DockMagnifyChild.strip + body)

    static let body = #"""
        @MainActor extension Strip {
            static func parts(_ view: CandidateView, _ index: Int) -> MagnifiedParts {
                guard let parts = view.pillParts(index) else {
                    Check.expect(false, "pillParts(\(index)) is nil")
                    return MagnifiedParts(scale: 1, primary: .zero, baseline: 0, keycap: nil, description: nil, descriptionText: nil, action: nil)
                }
                return parts
            }

            static func content() {
                func check(_ view: CandidateView, _ label: String) {
                    guard let focus = view.pillFocus else {
                        Check.expect(false, "\(label): pillFocus is nil")
                        return
                    }
                    for index in 0..<count {
                        let expected = CGFloat(RowMagnification.scale(distance: Double(index) - Double(focus)))
                        Check.near(view.pillScale(index), expected, "\(label) pill \(index) scale at focus \(focus)", tolerance: 1e-3)
                        let box = slot(view, index)
                        let seen = parts(view, index)
                        Check.near(seen.scale, view.pillScale(index), "\(label) pill \(index) parts.scale", tolerance: 1e-6)
                        Check.near(seen.primary.midX, box.midX, "\(label) pill \(index) content midX")
                        Check.near(seen.primary.midY, box.midY, "\(label) pill \(index) content midY")
                        Check.near(seen.primary.width, view.pillScale(index) * width(index), "\(label) pill \(index) content width", tolerance: 1)
                        Check.inside(seen.primary, box, "\(label) pill \(index) content")
                        Check.expect(seen.keycap == nil && seen.description == nil && seen.action == nil, "\(label) pill \(index): keycap, description and action must be nil")
                    }
                }
                let view = Rig.rest(Fixtures.stripPanel())
                for pill in 0..<count {
                    view.model.candidatesHighlighted = pill
                    Check.near(view.pillFocus ?? -99, CGFloat(pill), "pillFocus at rest with pill \(pill) highlighted", tolerance: 1e-9)
                    check(view, "at rest with pill \(pill) highlighted")
                }
                view.model.candidatesHighlighted = 0
                let expected: [CGFloat] = [1.12, 1.06, 1.02, 1, 1]
                for index in 0..<count { Check.near(view.pillScale(index), expected[index], "static scale of pill \(index) with pill 0 highlighted", tolerance: 1e-3) }
                for (from, to) in [(0, 1), (0, count - 1), (count - 1, 2)] {
                    let panel = shown(pill: from)
                    move(panel, pill: to)
                    for step in 0...14 {
                        check(panel.view, "step \(step) of \(from)->\(to)")
                        fakeNow += 0.01
                    }
                }
            }

            static func highlight() {
                let still = shown(pill: 0, reduceMotion: true)
                move(still, pill: 3)
                Check.same(still.view.pillSelectionFrame ?? .zero, highlightFrame(still.view, 3), "pillSelectionFrame at once with Reduce Motion", tolerance: 1)
                for (from, to) in [(0, 1), (0, count - 1), (count - 1, 2)] {
                    let panel = shown(pill: from)
                    Check.same(panel.view.pillSelectionFrame ?? .zero, highlightFrame(panel.view, from), "pillSelectionFrame before the move \(from)->\(to)", tolerance: 1)
                    move(panel, pill: to)
                    for step in 0...14 {
                        Check.same(panel.view.pillSelectionFrame ?? .zero, highlightFrame(panel.view, to), "step \(step) of \(from)->\(to) pillSelectionFrame on pill \(to)", tolerance: 1)
                        fakeNow += 0.01
                    }
                }
            }

            static func motion() {
                let panel = shown(pill: 0)
                let view = panel.view
                Check.near(view.pillFocus ?? -99, 0, "pillFocus before the key", tolerance: 1e-9)
                move(panel, pill: 1)
                Check.near(view.pillFocus ?? -99, 0, "pillFocus at the instant of the key", tolerance: 1e-3)
                Check.near(view.pillScale(1), 1.06, "pill 1 scale at the instant of the key", tolerance: 1e-3)
                var previous = view.pillFocus ?? -99
                for step in 1...30 {
                    fakeNow = 1000 + Double(step) * 0.005
                    let seen = view.pillFocus ?? -99
                    Check.expect(seen >= previous - 1e-6, "pillFocus went back from \(previous) to \(seen) at \(Double(step) * 0.005) s")
                    Check.expect(seen <= 1 + 1e-6, "pillFocus \(seen) passed the target 1 at \(Double(step) * 0.005) s")
                    previous = seen
                }
                fakeNow = 1000.055
                let half = view.pillFocus ?? -99
                Check.expect(half > 0.5 && half < 1, "pillFocus at half the duration expected strictly between 0.5 and 1 (ease-out), saw \(half)")
                fakeNow = 1000.11
                Check.near(view.pillFocus ?? -99, 1, "pillFocus at 0.11 s", tolerance: 1e-6)
                Check.near(view.pillScale(1), 1.12, "pill 1 scale at 0.11 s", tolerance: 1e-3)

                let again = shown(pill: 0)
                move(again, pill: 1)
                fakeNow = 1000.05
                let before = again.view.pillFocus ?? -99
                Check.expect(before > 0 && before < 1, "pillFocus at 50 ms expected strictly between 0 and 1, saw \(before)")
                move(again, pill: 3)
                Check.near(again.view.pillFocus ?? -99, before, "pillFocus right after the retarget (no jump)", tolerance: 1e-6)
                fakeNow = 1000.05 + 0.055
                let middle = again.view.pillFocus ?? -99
                Check.expect(middle > before && middle < 3 - 1e-3, "pillFocus must still be on its way to 3 at +55 ms, saw \(middle)")
                fakeNow = 1000.05 + 0.11
                Check.near(again.view.pillFocus ?? -99, 3, "pillFocus 0.11 s after the retarget", tolerance: 1e-6)

                let stopped = shown(pill: 0)
                move(stopped, pill: 1)
                fakeNow = 1000.04
                let first = stopped.view.pillFocus ?? -99
                RunLoop.current.run(until: Date().addingTimeInterval(0.3))
                Check.near(stopped.view.pillFocus ?? -99, first, "pillFocus after 0.3 s of real time with a stopped clock", tolerance: 1e-9)
            }

            static func jumps() {
                let still = shown(pill: 0, reduceMotion: true)
                move(still, pill: 3)
                Check.near(still.view.pillFocus ?? -99, 3, "pillFocus at once with Reduce Motion", tolerance: 1e-9)
                Check.near(still.view.pillScale(3), 1.12, "pill 3 scale at once with Reduce Motion", tolerance: 1e-3)

                let changed = shown(pill: 0)
                let other = "1 你们   2 泥们   3 拟们   4 尼们   5 倪们"
                Rig.select(changed, Fixtures.stripPanel(row: 0, pill: 3, candidates: other), 0)
                Check.near(changed.view.pillFocus ?? -99, 3, "pillFocus at once after the candidates string changed", tolerance: 1e-9)

                fakeNow = 1000
                CandidateView.magnifyClock = { fakeNow }
                CandidateView.magnifyReducesMotion = { false }
                let hidden = CandidatePanel()
                hidden.view.model = Fixtures.stripPanel(row: 0, pill: 0)
                hidden.view.model = Fixtures.stripPanel(row: 0, pill: 3)
                Check.near(hidden.view.pillFocus ?? -99, 3, "pillFocus at once in a panel that is not shown", tolerance: 1e-9)
            }

            static func independent() {
                let rows = shown(row: 0, pill: 2)
                Rig.select(rows, Fixtures.stripPanel(row: 3, pill: 2), 3)
                for step in 0...14 {
                    Check.near(rows.view.pillFocus ?? -99, 2, "step \(step) pillFocus while only the rows' highlight moves", tolerance: 1e-9)
                    Check.same(rows.view.pillSelectionFrame ?? .zero, highlightFrame(rows.view, 2), "step \(step) pillSelectionFrame while only the rows' highlight moves", tolerance: 1)
                    fakeNow += 0.01
                }
                Check.expect((rows.view.magnifyFocus ?? -99) > 2.5, "the rows' focus should be near 3 after 0.15 s, saw \(String(describing: rows.view.magnifyFocus))")

                let strip = shown(row: 3, pill: 0)
                move(strip, row: 3, pill: 4)
                var moved = false
                for step in 0...14 {
                    Check.near(strip.view.magnifyFocus ?? -99, 3, "step \(step) rows' focus while only the strip's highlight moves", tolerance: 1e-9)
                    if step > 0 && step < 10, let focus = strip.view.pillFocus, focus > 0.1 && focus < 3.9 { moved = true }
                    fakeNow += 0.01
                }
                Check.expect(moved, "the strip's focus should have been on its way between 0 and 4 during the move")
                Check.near(strip.view.pillFocus ?? -99, 4, "pillFocus after the move", tolerance: 1e-6)
            }

            static func none() {
                let view = Rig.rest(Fixtures.candidatePanel())
                Check.expect(view.pillFocus == nil, "pillFocus without a strip: expected nil, saw \(String(describing: view.pillFocus))")
                Check.near(view.pillScale(0), 1, "pillScale without a strip", tolerance: 1e-9)
                Check.expect(view.pillParts(0) == nil, "pillParts(0) without a strip: expected nil")
                Check.expect(view.pillSelectionFrame == nil, "pillSelectionFrame without a strip: expected nil")
                let withStrip = Rig.rest(Fixtures.stripPanel())
                Check.expect(withStrip.pillParts(count) == nil, "pillParts(\(count)) past the last pill: expected nil")
                Check.expect(withStrip.pillParts(-1) == nil, "pillParts(-1): expected nil")
            }
        }

        """#
}
