import Foundation
import Testing

@Suite(.serialized)
struct DockMagnifyRenderTests {
    @Test func redrawingOnlyABandOfARowAtRestSelectedTwoDrawsTheSamePixelsAsTheWholeView() throws {
        try DockMagnifyRenderChild.child.run("bandsTwo")
    }

    @Test func redrawingOnlyABandOfARowAtRestSelectedThreeDrawsTheSamePixelsAsTheWholeView() throws {
        try DockMagnifyRenderChild.child.run("bandsThree")
    }

    @Test func aRowsTextWithAnyNewlineIsLaidOutAsTallAsTheSameTextWithALineFeed() throws {
        try DockMagnifyRenderChild.child.run("newlines")
    }

    @Test func aCommentWithANewlineKeepsItsSecondLineInTheRow() throws {
        try DockMagnifyRenderChild.child.run("commentLines")
    }

    @Test func aDescriptionInDevanagariOrThaiStaysInsideItsRow() throws {
        try DockMagnifyRenderChild.child.run("scripts")
    }

    @Test func aPanelWithoutRowsKeepsTodaysSpaceBetweenTheInputLineAndItsStatus() throws {
        try DockMagnifyRenderChild.child.run("noRows")
    }

    @Test func theDrawnPrimaryTextGrowsWithItsReportedFrameInThePixels() throws {
        try DockMagnifyRenderChild.child.run("inkText")
    }

    @Test func theDrawnKeycapGrowsWithItsReportedFrameInThePixels() throws {
        try DockMagnifyRenderChild.child.run("inkKeycap")
    }

    @Test func theActionLabelAndTheAccentKeycapAreOnTheNewRowFromTheInstantOfTheKey() throws {
        try DockMagnifyRenderChild.child.run("decorations")
    }

    @Test func withReduceMotionTheActionLabelAndTheAccentKeycapAreOnTheNewRowAtOnce() throws {
        try DockMagnifyRenderChild.child.run("decorationsStill")
    }

    @Test func atTheInstantOfTheKeyTheHighlightFillIsOnTheNewRowNotOnTheOldOneOrBetween() throws {
        try DockMagnifyRenderChild.child.run("fill")
    }

    @Test func withReduceMotionTheHighlightFillIsOnTheNewRowAtOnce() throws {
        try DockMagnifyRenderChild.child.run("fillStill")
    }

    @Test func theSelectedRowsIconTileLooksTheSameAsOnAnUnselectedRowInLightMode() throws {
        try DockMagnifyRenderChild.child.run("iconTile")
    }
}

private enum DockMagnifyRenderChild {
    static let child = DockMagnifyChild(name: "render", scenarios: [
        ("bandsTwo", "Render.bands(2)"), ("bandsThree", "Render.bands(3)"), ("newlines", "Render.newlines()"),
        ("commentLines", "Render.commentLines()"), ("scripts", "Render.scripts()"), ("noRows", "Render.noRows()"),
        ("decorations", "Render.decorations(reduceMotion: false)"), ("decorationsStill", "Render.decorations(reduceMotion: true)"),
        ("inkText", "Render.ink(keycap: false)"), ("inkKeycap", "Render.ink(keycap: true)"),
        ("fill", "Render.fill(reduceMotion: false)"), ("fillStill", "Render.fill(reduceMotion: true)"), ("iconTile", "Render.iconTile()")],
        body: DockMagnifyChild.pixels + body)

    static let body = #"""
        @MainActor enum Render {
            static func prepared(_ model: PanelModel) -> CandidateView {
                let view = Rig.rest(model)
                view.appearance = NSAppearance(named: .aqua)
                view.drawsBackground = true
                view.frame = NSRect(origin: .zero, size: view.contentSize)
                return view
            }

            static func headerPanel() -> PanelModel {
                var rows = [PanelModel.Row(label: "0", text: "the original sentence", kind: .original, action: "Original")]
                let texts = ["Hello there", "Good morning", "Thank you", "See you soon"]
                for (index, text) in texts.enumerated() {
                    rows.append(PanelModel.Row(label: "\(index + 1)", text: text, comment: "a greeting", kind: .translation))
                }
                return PanelModel(rows: rows, footer: "⏎ insert · ↑↓ choose")
            }

            static func bands(_ selected: Int) {
                let view = prepared(headerPanel())
                view.model.highlighted = selected
                guard let full = Snapshot(view, view.bounds), let first = view.rowFrame(0),
                      let last = view.rowFrame(view.model.rows.count - 1) else {
                    Check.expect(false, "no snapshot")
                    return
                }
                let s = full.scale
                var top = floor(first.minY)
                while top + 6 <= ceil(last.maxY) {
                    let band = NSRect(x: 0, y: top, width: view.bounds.width, height: 6)
                    top += 3
                    guard let part = Snapshot(view, band) else { continue }
                    var differing = 0, total = 0
                    let border = Int(s)
                    for y in border..<(part.rep.pixelsHigh - border) {
                        for x in border..<(part.rep.pixelsWide - border) {
                            let fx = x + Int(band.minX * s), fy = y + Int(band.minY * s)
                            for c in 0..<3 {
                                total += 1
                                if abs(part.channel(x, y, c) - full.channel(fx, fy, c)) > 8 { differing += 1 }
                            }
                        }
                    }
                    Check.expect(Double(differing) <= 0.01 * Double(total),
                                 "selected row \(selected): band y \(band.minY)-\(band.maxY) drawn alone differs from the whole render in \(differing) of \(total) bytes")
                }
            }

            static func height(_ model: PanelModel) -> CGFloat {
                Rig.rest(model).rowFrame(0)?.height ?? -1
            }

            static func single(_ text: String, comment: String = "") -> PanelModel {
                PanelModel(rows: [PanelModel.Row(label: "1", text: text, comment: comment, kind: .translation)])
            }

            static func newlines() {
                let reference = height(single("first line\nsecond line"))
                Check.expect(reference > height(single("first line")) + 5, "a line feed must lay out two lines: \(reference) vs \(height(single("first line")))")
                for (name, separator) in [("CR LF", "\r\n"), ("LS", "\u{2028}"), ("CR", "\r")] {
                    Check.near(height(single("first line" + separator + "second line")), reference, "row height with \(name)")
                }
            }

            static func commentLines() {
                let one = height(single("@note", comment: "Save a note in your notes app"))
                let two = height(single("@note", comment: "Save a note\nin your notes app"))
                Check.expect(two >= one + 10, "a two-line comment should make the row at least 10 pt taller: one line \(one), two lines \(two)")
            }

            static func scripts() {
                for withAction in [true, false] {
                    let action: String? = withAction ? "Run" : nil
                    let rows = [
                        PanelModel.Row(label: "1", text: "namaste", comment: "नमस्ते दुनिया", kind: .candidate, action: action),
                        PanelModel.Row(label: "2", text: "sawasdee", comment: "สวัสดีชาวโลก", kind: .candidate, action: action),
                        PanelModel.Row(label: "3", text: "hello", comment: "hello world", kind: .candidate, action: action)]
                    let view = Rig.rest(PanelModel(rows: rows))
                    for selected in 0..<3 {
                        view.model.highlighted = selected
                        for index in 0..<3 {
                            let parts = Rig.parts(view, index)
                            guard let resting = view.rowFrame(index) else { continue }
                            let frame = Check.band(resting, parts.scale, in: view.bounds)
                            let label = "action \(withAction) row \(index) with \(selected) selected"
                            Check.inside(parts.primary, frame, "\(label) primary")
                            if let description = parts.description { Check.inside(description, frame, "\(label) description") }
                        }
                    }
                }
            }

            static func noRows() {
                let model = PanelModel(rows: [], status: .hint("No command matches"), input: PanelModel.Input(text: "@xyz", caret: 4))
                let view = Rig.rest(model)
                guard let rule = view.topRuleY, let status = view.statusFrame else {
                    Check.expect(false, "no separator or no status: \(String(describing: view.topRuleY)) \(String(describing: view.statusFrame))")
                    return
                }
                Check.near(status.minY - rule, CandidateView.Metrics.rowInsetY, "space between the separator and the status")
            }

            static func inkBox(_ shot: Snapshot, in region: NSRect, background: [Int]) -> NSRect? {
                let s = shot.scale
                var minX = Int.max, minY = Int.max, maxX = -1, maxY = -1
                for y in Int(region.minY * s)..<Int(region.maxY * s) {
                    for x in Int(region.minX * s)..<Int(region.maxX * s) {
                        let differs = (0..<3).contains { abs(shot.channel(x, y, $0) - background[$0]) > 40 }
                        if differs { minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y) }
                    }
                }
                guard maxX >= 0 else { return nil }
                return NSRect(x: CGFloat(minX) / s, y: CGFloat(minY) / s, width: CGFloat(maxX + 1 - minX) / s, height: CGFloat(maxY + 1 - minY) / s)
            }

            static func actionInk(_ shot: Snapshot, _ view: CandidateView, _ index: Int) -> Int {
                guard let action = view.magnifiedParts(index)?.action else { return -1 }
                let background = shot.pixel(atPoint: NSPoint(x: action.minX - 3, y: action.midY))
                let s = shot.scale
                var count = 0
                for y in Int(action.minY * s)..<Int(action.maxY * s) {
                    for x in Int(action.minX * s)..<Int(action.maxX * s) where (0..<3).contains(where: { abs(shot.channel(x, y, $0) - background[$0]) > 40 }) {
                        count += 1
                    }
                }
                return count
            }

            static func keycapProbe(_ shot: Snapshot, _ view: CandidateView, _ index: Int) -> [Int] {
                guard let cap = view.magnifiedParts(index)?.keycap else { return [-1, -1, -1] }
                return shot.pixel(atPoint: NSPoint(x: cap.minX + 3, y: cap.midY))
            }

            static func differs(_ a: [Int], _ b: [Int]) -> Bool {
                (0..<3).contains { abs(a[$0] - b[$0]) > 40 }
            }

            static func decorations(reduceMotion: Bool) {
                let model = Fixtures.commandPanel()
                let panel = Rig.shown(model, selected: 0, reduceMotion: reduceMotion)
                let view = panel.view
                view.appearance = NSAppearance(named: .aqua)
                func snap() -> Snapshot? { Snapshot(view, view.bounds) }
                guard let first = snap() else {
                    Check.expect(false, "no snapshot")
                    return
                }
                Rig.select(panel, model, 1)
                guard let key = snap() else { return }
                fakeNow += 0.055
                guard let middle = snap() else { return }
                fakeNow += 0.2
                guard let settled = snap() else { return }
                let plain0 = keycapProbe(settled, view, 0), plain1 = keycapProbe(first, view, 1)
                let rows: [(String, Snapshot, Bool)] = [("at rest on row 0", first, true), ("at the key", key, false),
                                                        ("55 ms after the key", middle, false), ("after 0.2 s", settled, false)]
                for (name, shot, onRowZero) in rows {
                    let ink0 = actionInk(shot, view, 0), ink1 = actionInk(shot, view, 1)
                    let accent0 = differs(keycapProbe(shot, view, 0), plain0), accent1 = differs(keycapProbe(shot, view, 1), plain1)
                    Check.expect((ink0 > 3) == onRowZero, "\(name): action label ink on row 0 expected \(onRowZero), saw \(ink0) px")
                    Check.expect((ink1 > 3) == !onRowZero, "\(name): action label ink on row 1 expected \(!onRowZero), saw \(ink1) px")
                    Check.expect(accent0 == onRowZero, "\(name): accent keycap on row 0 expected \(onRowZero), saw \(accent0)")
                    Check.expect(accent1 == !onRowZero, "\(name): accent keycap on row 1 expected \(!onRowZero), saw \(accent1)")
                }
            }

            static func fill(reduceMotion: Bool) {
                let model = Fixtures.commandPanel()
                let panel = Rig.shown(model, selected: 0, reduceMotion: reduceMotion)
                let view = panel.view
                view.appearance = NSAppearance(named: .aqua)
                guard let a = view.rowFrame(0), let b = view.rowFrame(1) else { return }
                func probe(_ shot: Snapshot, _ frame: NSRect, _ dy: CGFloat = 0) -> [Int] {
                    shot.pixel(atPoint: NSPoint(x: frame.minX + 4, y: frame.midY + dy))
                }
                Rig.select(panel, model, 1)
                guard let key = Snapshot(view, view.bounds) else { return }
                fakeNow += 0.055
                guard let middle = Snapshot(view, view.bounds) else { return }
                fakeNow += 0.2
                guard let settled = Snapshot(view, view.bounds) else { return }
                let highlight = probe(settled, b), plain = probe(settled, a)
                Check.expect(!Colors.close(highlight, plain, tolerance: 12), "fixture: the highlight \(highlight) must differ from the plain row \(plain)")
                for (name, shot) in [("at the key", key), ("55 ms after the key", middle), ("after 0.2 s", settled)] {
                    Check.expect(Colors.close(probe(shot, b), highlight, tolerance: 6), "\(name): new row 1 expected the highlight fill \(highlight), saw \(probe(shot, b))")
                    Check.expect(Colors.close(probe(shot, a), plain, tolerance: 6), "\(name): old row 0 expected no highlight \(plain), saw \(probe(shot, a))")
                    Check.expect(Colors.close(probe(shot, b, b.height / 2 - 6), highlight, tolerance: 6),
                                 "\(name): the lower edge of new row 1 expected the highlight fill \(highlight), saw \(probe(shot, b, b.height / 2 - 6))")
                    Check.expect(Colors.close(probe(shot, a, a.height / 2 - 6), plain, tolerance: 6),
                                 "\(name): the lower edge of old row 0 expected no highlight \(plain), saw \(probe(shot, a, a.height / 2 - 6))")
                }
            }

            static func iconTile() {
                let model = Fixtures.iconPanel()
                for index in 0..<model.rows.count {
                    var shots: [(String, [[Int]])] = []
                    for selected in [Optional(index), nil] {
                        let view = prepared(model)
                        view.model.highlighted = selected
                        guard let shot = Snapshot(view, view.bounds), view.rowLayouts.indices.contains(index),
                              let tile = Rig.icon(view, index) else {
                            Check.expect(false, "row \(index): no snapshot or no icon frame")
                            return
                        }
                        let inset = 2.5 * view.magnifyScale(index)
                        let points = [NSPoint(x: tile.minX + inset, y: tile.minY + inset), NSPoint(x: tile.maxX - inset, y: tile.minY + inset),
                                      NSPoint(x: tile.minX + inset, y: tile.maxY - inset), NSPoint(x: tile.maxX - inset, y: tile.maxY - inset)]
                        shots.append((selected == nil ? "unselected" : "selected", points.map { shot.pixel(atPoint: $0) }))
                        if selected == nil {
                            let outside = shot.pixel(atPoint: NSPoint(x: tile.minX - 3, y: tile.midY))
                            Check.expect(!Colors.close(points.map { shot.pixel(atPoint: $0) }[0], outside, tolerance: 8),
                                         "fixture: row \(index) tile corner must be visible against the panel, tile \(shot.pixel(atPoint: points[0])) panel \(outside)")
                        }
                    }
                    for corner in 0..<4 {
                        Check.expect(Colors.close(shots[0].1[corner], shots[1].1[corner], tolerance: 6),
                                     "row \(index) tile corner \(corner): selected row shows \(shots[0].1[corner]), the same tile unselected shows \(shots[1].1[corner])")
                    }
                }
            }

            static func ink(keycap: Bool) {
                let row = 3
                let model = Fixtures.commandPanel()
                var boxes: [NSRect] = [], reported: [NSRect] = [], middle: CGFloat = 0
                for selected in [row, 0] {
                    let view = prepared(model)
                    view.model.highlighted = selected
                    let parts = Rig.parts(view, row)
                    guard let frame = view.rowFrame(row), let shot = Snapshot(view, view.bounds, factor: 4) else {
                        Check.expect(false, "no snapshot")
                        return
                    }
                    var background = shot.pixel(atPoint: NSPoint(x: frame.minX + 3, y: frame.midY))
                    if keycap, let cap = parts.keycap { background = shot.pixel(atPoint: NSPoint(x: cap.minX + 2.5, y: cap.midY)) }
                    var region: NSRect
                    if keycap {
                        region = (parts.keycap ?? .zero).insetBy(dx: 5, dy: 4)
                    } else {
                        region = NSRect(x: parts.primary.minX - 4, y: frame.minY, width: parts.primary.width + 6, height: frame.height)
                        if let description = parts.description { region.size.width = min(region.width, description.minX - region.minX) }
                    }
                    guard let box = inkBox(shot, in: region.intersection(frame), background: background) else {
                        Check.expect(false, "no ink found in \(region) with row \(selected) selected")
                        return
                    }
                    boxes.append(box)
                    reported.append(keycap ? parts.keycap ?? .zero : parts.primary)
                    middle = frame.midY
                }
                guard boxes.count == 2 else { return }
                let (peak, resting) = (boxes[0], boxes[1])
                if keycap {
                    Check.near(peak.midX - reported[0].midX, 1.12 * (resting.midX - reported[1].midX), "keycap ink x in its keycap", tolerance: 0.75)
                    Check.near(peak.midY - reported[0].midY, 1.12 * (resting.midY - reported[1].midY), "keycap ink y in its keycap", tolerance: 0.75)
                    Check.near(peak.width / resting.width, 1.12, "keycap digit ink width ratio", tolerance: 0.1)
                } else {
                    Check.near(peak.minX - reported[0].minX, 1.12 * (resting.minX - reported[1].minX), "primary ink left edge in its frame", tolerance: 1)
                    Check.near(peak.width / resting.width, 1.12, "primary ink width ratio", tolerance: 0.04)
                    Check.near(peak.maxY - middle, 1.12 * (resting.maxY - middle), "primary ink bottom from the row's middle", tolerance: 1)
                }
            }
        }

        """#
}
