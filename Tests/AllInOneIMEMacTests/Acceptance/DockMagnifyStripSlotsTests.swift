import Foundation
import Testing

@Suite(.serialized)
struct DockMagnifyStripSlotsTests {
    @Test func theStripsSlotsAreFixedWideEnoughForTheWholePillsPeakAndKeepSixPointsBetweenThem() throws {
        try DockMagnifyStripSlotsChild.child.run("slots")
    }

    @Test func atTheInstantOfTheKeyTheStripsHighlightFillIsOnTheNewPillNotTheOldOne() throws {
        try DockMagnifyStripSlotsChild.child.run("fill")
    }
}

private enum DockMagnifyStripSlotsChild {
    static let child = DockMagnifyChild(name: "stripslots", scenarios: [("slots", "Strip.slots()"), ("fill", "Strip.fill()")],
                                        body: DockMagnifyChild.pixels + DockMagnifyChild.strip + body)

    static let body = #"""
        @MainActor extension Strip {
            static func slots() {
                let view = Rig.rest(Fixtures.stripPanel())
                Check.expect(view.pills.count == count, "the fixture should lay out \(count) pills, saw \(view.pills.count)")
                let plain = (0..<count).map { slot(view, $0) }
                let size = view.contentSize
                func check(_ view: CandidateView, _ label: String) {
                    for index in 0..<count {
                        Check.same(slot(view, index), plain[index], "\(label) slot \(index)")
                    }
                    Check.expect(view.contentSize == size, "\(label) contentSize expected \(size), saw \(view.contentSize)")
                }
                for index in 0..<count {
                    Check.near(plain[index].width, 1.12 * (2 * CandidateView.Metrics.pillInsetX + width(index)), "slot \(index) width", tolerance: 1.01)
                }
                for index in 1..<count {
                    Check.near(plain[index].minX - plain[index - 1].maxX, CandidateView.Metrics.pillGap, "gap between slots \(index - 1) and \(index)")
                    Check.near(plain[index].minY, plain[0].minY, "slot \(index) minY")
                }
                for pill in 0..<count {
                    view.model.candidatesHighlighted = pill
                    check(view, "pill \(pill) highlighted")
                }
                for (from, to) in [(0, 1), (0, count - 1), (count - 1, 2)] {
                    let panel = shown(pill: from)
                    move(panel, pill: to)
                    for step in 0...14 {
                        check(panel.view, "step \(step) of \(from)->\(to)")
                        fakeNow += 0.01
                    }
                }
            }
            static func fill() {
                for reduceMotion in [false, true] {
                    let panel = shown(pill: 0, reduceMotion: reduceMotion)
                    let view = panel.view
                    view.appearance = NSAppearance(named: .aqua)
                    let a = slot(view, 0), b = slot(view, 1)
                    func probe(_ shot: Snapshot, _ frame: NSRect) -> [Int] { shot.pixel(atPoint: NSPoint(x: frame.minX + 3, y: frame.midY)) }
                    move(panel, pill: 1)
                    guard let key = Snapshot(view, view.bounds) else { return }
                    fakeNow += 0.055
                    guard let middle = Snapshot(view, view.bounds) else { return }
                    fakeNow += 0.2
                    guard let settled = Snapshot(view, view.bounds) else { return }
                    let highlight = probe(settled, b), plain = probe(settled, a)
                    Check.expect(!Colors.close(highlight, plain, tolerance: 12), "fixture: the highlight \(highlight) must differ from the plain pill \(plain)")
                    for (name, shot) in [("at the key", key), ("55 ms after the key", middle), ("after 0.2 s", settled)] {
                        Check.expect(Colors.close(probe(shot, b), highlight, tolerance: 6), "reduceMotion \(reduceMotion) \(name): new pill 1 expected the highlight fill \(highlight), saw \(probe(shot, b))")
                        Check.expect(Colors.close(probe(shot, a), plain, tolerance: 6), "reduceMotion \(reduceMotion) \(name): old pill 0 expected no highlight \(plain), saw \(probe(shot, a))")
                    }
                }
            }
        }

        """#
}
