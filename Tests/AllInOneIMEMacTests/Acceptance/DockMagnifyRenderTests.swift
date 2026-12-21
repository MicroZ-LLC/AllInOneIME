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

    @Test func theDrawnPrimaryTextScalesFromItsLeftEdgeAndBaselineInThePixels() throws {
        try DockMagnifyRenderChild.child.run("inkText")
    }

    @Test func theDrawnKeycapScalesAboutItsCentreInThePixels() throws {
        try DockMagnifyRenderChild.child.run("inkKeycap")
    }
}

private enum DockMagnifyRenderChild {
    static let child = DockMagnifyChild(name: "render", scenarios: [
        ("bandsTwo", "Render.bands(2)"), ("bandsThree", "Render.bands(3)"), ("newlines", "Render.newlines()"),
        ("commentLines", "Render.commentLines()"), ("scripts", "Render.scripts()"), ("noRows", "Render.noRows()"),
        ("inkText", "Render.ink(keycap: false)"), ("inkKeycap", "Render.ink(keycap: true)")], body: body)

    static let body = #"""
        @MainActor struct Snapshot {
            let rep: NSBitmapImageRep
            let scale: CGFloat
            let origin: NSPoint

            init?(_ view: CandidateView, _ rect: NSRect) {
                guard let rep = view.bitmapImageRepForCachingDisplay(in: rect) else { return nil }
                view.cacheDisplay(in: rect, to: rep)
                self.rep = rep
                scale = CGFloat(rep.pixelsWide) / rect.width
                origin = rect.origin
            }

            func channel(_ x: Int, _ y: Int, _ index: Int) -> Int {
                guard let data = rep.bitmapData else { return 0 }
                return Int(data[y * rep.bytesPerRow + x * (rep.bitsPerPixel / 8) + index])
            }

            func pixel(atPoint point: NSPoint) -> [Int] {
                let x = Int((point.x - origin.x) * scale), y = Int((point.y - origin.y) * scale)
                return (0..<3).map { channel(x, y, $0) }
            }
        }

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
                            guard let frame = view.rowFrame(index) else { continue }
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

            static func ink(keycap: Bool) {
                let row = 3
                let model = Fixtures.commandPanel()
                var boxes: [NSRect] = []
                for selected in [row, 0] {
                    let view = prepared(model)
                    view.model.highlighted = selected
                    let parts = Rig.parts(view, row)
                    guard let frame = view.rowFrame(row), let shot = Snapshot(view, view.bounds) else {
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
                }
                guard boxes.count == 2 else { return }
                let (peak, resting) = (boxes[0], boxes[1])
                if keycap {
                    Check.near(peak.midX, resting.midX, "keycap ink centre x", tolerance: 0.75)
                    Check.near(peak.midY, resting.midY, "keycap ink centre y", tolerance: 0.75)
                    Check.near(peak.width / resting.width, 1.12, "keycap digit ink width ratio", tolerance: 0.1)
                } else {
                    Check.near(peak.minX, resting.minX, "primary ink left edge", tolerance: 1)
                    Check.near(peak.width / resting.width, 1.12, "primary ink width ratio", tolerance: 0.04)
                    Check.near(peak.maxY, resting.maxY, "primary ink bottom", tolerance: 1)
                }
            }
        }

        """#
}
