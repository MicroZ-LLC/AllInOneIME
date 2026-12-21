import Foundation
import Testing

@Suite(.serialized)
struct DockMagnifyWholeCellsTests {
    @Test func horizontalSlotsAreWideEnoughForTheWholeCellsPeak() throws {
        try DockMagnifyWholeCellsChild.child.run("slots")
    }

    @Test func aHorizontalCellGrowsAsOneAboutItsSlotsCentre() throws {
        try DockMagnifyWholeCellsChild.child.run("cells")
    }

    @Test func thePillSlotsAreWideEnoughForTheWholePillsPeak() throws {
        try DockMagnifyWholeCellsChild.child.run("pillSlots")
    }

    @Test func aPillsBackgroundGrowsWithItsTextAndStaysClearOfItsNeighbours() throws {
        try DockMagnifyWholeCellsChild.child.run("pills")
    }

    @Test func aHeaderRowNeverGrows() throws {
        try DockMagnifyWholeCellsChild.child.run("header")
    }

    @Test func aConversationLineAndTextOfSeveralLinesNeverGrow() throws {
        try DockMagnifyWholeCellsChild.child.run("lines")
    }

    @Test func aRowWhoseSecondLineWrapsNeverGrows() throws {
        try DockMagnifyWholeCellsChild.child.run("wrappedSecond")
    }

    @Test func aClickPicksTheRowSeenUnderThePointer() throws {
        try DockMagnifyWholeCellsChild.child.run("clicks")
    }

    @Test func aClickInTheHorizontalListPicksTheItemUnderThePointer() throws {
        try DockMagnifyWholeCellsChild.child.run("cellClicks")
    }

    @Test func eachRowsAccessibilityElementEnclosesTheGrownRow() throws {
        try DockMagnifyWholeCellsChild.child.run("accessibility")
    }
}

private enum DockMagnifyWholeCellsChild {
    static let child = DockMagnifyChild(name: "wholecells", scenarios: [
        ("slots", "Cell.slots()"), ("cells", "Cell.cells()"), ("pillSlots", "Cell.pillSlots()"), ("pills", "Cell.pills()"),
        ("header", "Cell.header()"), ("lines", "Cell.lines()"), ("wrappedSecond", "Cell.wrappedSecond()"),
        ("clicks", "Cell.clicks()"), ("cellClicks", "Cell.cellClicks()"), ("accessibility", "Cell.accessibility()")],
        body: DockMagnifyChild.strip + DockMagnifyChild.whole + body)

    static let body = #"""
        @MainActor enum Cell {
            static var model: PanelModel {
                var model = Fixtures.horizontalPanel()
                model.rows[1].comment = "nǐ hǎo"
                return model
            }

            static func slots() {
                let view = Whole.sized(model, nil)
                let font = CandidateView.Fonts.candidate
                let height = max(ceil(font.ascender - font.descender + font.leading), 20) + 10
                for (index, row) in model.rows.enumerated() {
                    guard let slot = view.rowFrame(index) else { continue }
                    let comment = row.comment.isEmpty ? 0
                        : 6 + NSAttributedString(string: row.comment, attributes: [.font: CandidateView.Fonts.comment]).size().width
                    let natural = 16 + CandidateView.keycapWidth(row.label) + CandidateView.Metrics.cellLabelGap
                        + Fixtures.width(row, selected: true) + comment
                    Check.expect(slot.width >= 1.12 * natural - 1, "slot \(index) is \(slot.width), the whole cell at peak needs \(1.12 * natural)")
                    Check.near(slot.height, height, "slot \(index) height")
                    if index > 0, let before = view.rowFrame(index - 1), abs(before.minY - slot.minY) < 1 {
                        Check.near(slot.minX - before.maxX, 4, "gap before slot \(index)")
                    }
                }
            }

            static func cell(_ label: String, _ view: CandidateView, _ rest: CandidateView) {
                for index in model.rows.indices {
                    guard let slot = view.rowFrame(index), let still = rest.rowFrame(index) else { continue }
                    let s = view.magnifyScale(index), tag = "\(label) item \(index)"
                    Check.same(slot, still, "\(tag) slot")
                    let shown = Whole.leading(view, index), plain = Whole.leading(rest, index)
                    Check.expect(shown.count == plain.count, "\(tag): parts \(shown.map(\.0)), at rest \(plain.map(\.0))")
                    for ((name, part), (_, before)) in zip(shown, plain) {
                        let width = name == "primary" ? Fixtures.width(model.rows[index], selected: index == view.model.highlighted) : before.width
                        Check.near(part.width, s * width, "\(tag) \(name) width at scale \(s)", tolerance: 1)
                        Check.near(part.height, s * before.height, "\(tag) \(name) height at scale \(s)", tolerance: 0.75)
                        Check.near(part.midX - slot.midX, s * (before.midX - still.midX), "\(tag) \(name) x from the slot's centre", tolerance: 1)
                        Check.near(part.midY - slot.midY, s * (before.midY - still.midY), "\(tag) \(name) y from the slot's centre", tolerance: 0.75)
                    }
                }
                guard let selected = view.model.highlighted, let slot = view.rowFrame(selected), let selection = view.selectionFrame else {
                    Check.expect(false, "\(label): no selection")
                    return
                }
                let s = view.magnifyScale(selected)
                Check.near(selection.width, slot.width * s / Whole.peak, "\(label): selection width at scale \(s)", tolerance: 1)
                Check.near(selection.height, s * slot.height, "\(label): selection height at scale \(s)")
                Check.near(selection.midX, slot.midX, "\(label): selection midX")
                Check.near(selection.midY, slot.midY, "\(label): selection midY")
                for (name, part) in Whole.leading(view, selected) { Check.inside(part, selection, "\(label) \(name) in the grown cell") }
                Check.inside(selection, view.bounds, "\(label) grown cell in the panel")
            }

            static func cells() {
                let rest = Whole.sized(model, nil)
                for selected in model.rows.indices { cell("selected \(selected)", Whole.sized(model, selected), rest) }
                for (from, to) in Whole.moves(model.rows.count) {
                    Rig.each(model, from: from, to: to, steps: 12) { view, step in cell("\(from)->\(to) step \(step)", view, rest) }
                }
            }

            static func pillSlots() {
                let view = Whole.sized(Fixtures.stripPanel(), 0)
                for index in 0..<Strip.count {
                    let box = Strip.slot(view, index)
                    let needed = 1.12 * (2 * CandidateView.Metrics.pillInsetX + Strip.width(index))
                    Check.expect(box.width >= needed - 0.5, "pill slot \(index) is \(box.width), the whole pill at peak needs \(needed)")
                    if index > 0 { Check.near(box.minX - Strip.slot(view, index - 1).maxX, 6, "gap before pill \(index)") }
                }
            }

            static func pill(_ label: String, _ view: CandidateView) {
                let selected = view.model.candidatesHighlighted, s = view.pillScale(selected)
                let box = Strip.slot(view, selected)
                guard let selection = view.pillSelectionFrame else {
                    Check.expect(false, "\(label): no pillSelectionFrame")
                    return
                }
                Check.near(selection.width, box.width * s / Whole.peak, "\(label): pill background width at scale \(s)", tolerance: 1)
                Check.near(selection.height, s * CandidateView.Metrics.pillHeight, "\(label): pill background height at scale \(s)")
                Check.near(selection.midX, box.midX, "\(label): pill background midX")
                Check.near(selection.midY, box.midY, "\(label): pill background midY")
                Check.inside(selection, view.bounds, "\(label) pill background in the panel")
                for index in 0..<Strip.count {
                    guard let text = view.pillParts(index)?.primary else { continue }
                    if index == selected { Check.inside(text, selection, "\(label) text in its pill") }
                    else { Check.expect(!selection.intersects(text), "\(label): pill \(selected)'s background touches pill \(index)'s text") }
                }
            }

            static func pills() {
                for selected in 0..<Strip.count { pill("pill \(selected)", Whole.sized(Fixtures.stripPanel(pill: selected), 0)) }
                for (from, to) in Whole.moves(Strip.count) {
                    let panel = Strip.shown(pill: from)
                    Strip.move(panel, pill: to)
                    for step in 0...12 {
                        pill("\(from)->\(to) step \(step)", panel.view)
                        fakeNow += 0.01
                    }
                }
            }

            static func still(_ label: String, _ model: PanelModel, _ index: Int) {
                let rest = Whole.sized(model, nil)
                for selected in [index - 1, index, index + 1] where model.rows.indices.contains(selected) {
                    let view = Whole.sized(model, selected)
                    Check.near(view.magnifyScale(index), 1, "\(label): scale with row \(selected) selected", tolerance: 1e-9)
                    Check.near(Rig.parts(view, index).scale, 1, "\(label): parts.scale with row \(selected) selected", tolerance: 1e-9)
                    Check.near(Rig.parts(view, index).primary.height, Rig.parts(rest, index).primary.height, "\(label): text height with row \(selected) selected")
                    if selected == index {
                        Check.same(view.selectionFrame ?? .zero, view.rowFrame(index) ?? .zero, "\(label): selectionFrame vs rowFrame")
                    } else {
                        Check.same(Rig.parts(view, index).primary, Rig.parts(rest, index).primary, "\(label): text with row \(selected) selected")
                    }
                }
            }

            static func among(_ special: PanelModel.Row) -> PanelModel {
                let plain = PanelModel.Row(label: "1", text: "short", kind: .translation)
                return PanelModel(rows: [plain, special, plain], footer: "⏎ insert")
            }

            static func header() {
                let first = PanelModel.Row(label: "0", text: "the original sentence", kind: .original, action: "Original")
                let other = PanelModel.Row(label: "1", text: "Hello there", comment: "a greeting", kind: .translation)
                let model = PanelModel(rows: [first, other, other], footer: "⏎ insert")
                still("header", model, 0)
                let view = Whole.sized(model, 1)
                Check.near(view.magnifyScale(1), 1.12, "the row under the header still grows", tolerance: 1e-3)
                Check.expect(view.selectionFrame?.intersects(Rig.parts(view, 0).primary) == false, "row 1's background touches the header's text")
            }

            static func lines() {
                let long = String(repeating: "a sentence that goes on and on ", count: 8)
                let rows: [(String, PanelModel.Row)] = [
                    ("conversation line", PanelModel.Row(label: "", text: "an answer", kind: .translation, chatLine: .answer(badge: "AI", prefix: ""))),
                    ("text with a line feed", PanelModel.Row(label: "2", text: "first\nsecond", kind: .translation)),
                    ("wrapping text", PanelModel.Row(label: "2", text: long, kind: .translation)),
                    ("comment with a line feed", PanelModel.Row(label: "2", text: "@note", comment: "Save a note\nin your notes app", kind: .candidate))]
                for (name, row) in rows { still(name, among(row), 1) }
            }

            static func wrappedSecond() {
                let second = String(repeating: "这是一段很长的译文说明，", count: 8)
                let row = PanelModel.Row(label: "2", text: "Hello", kind: .translation, secondLine: second)
                let model = among(row)
                Check.expect((Whole.sized(model, nil).rowFrame(1)?.height ?? 0) > 55, "fixture: the second line should wrap")
                still("wrapped second line", model, 1)
            }

            static func clicker(_ model: PanelModel, _ selected: Int) -> (CandidatePanel, (NSPoint) -> [Int]) {
                let panel = Rig.shown(model, selected: selected, reduceMotion: true)
                final class Box { var picked: [Int] = [] }
                let box = Box()
                panel.take(by: panel, .init(select: { box.picked.append($0) }, delete: nil, scroll: nil, chip: nil, handoff: nil))
                return (panel, { point in
                    box.picked = []
                    let window = panel.view.convert(point, to: nil)
                    let event = NSEvent.mouseEvent(with: .leftMouseDown, location: window, modifierFlags: [], timestamp: 0,
                                                   windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
                    panel.view.mouseDown(with: event)
                    return box.picked
                })
            }

            static func clicks() {
                let model = Fixtures.commandPanel()
                for selected in [0, 3, 6] {
                    let (panel, click) = clicker(model, selected)
                    guard let frame = panel.view.rowFrame(selected) else { continue }
                    let inside = [("centre", NSPoint(x: frame.midX, y: frame.midY)), ("band above", NSPoint(x: frame.midX, y: frame.minY - 0.9)),
                                  ("band below", NSPoint(x: frame.midX, y: frame.maxY + 0.9)), ("left reach", NSPoint(x: frame.minX - 0.9, y: frame.midY)),
                                  ("right reach", NSPoint(x: frame.maxX + 0.9, y: frame.midY))]
                    for (name, point) in inside {
                        let picked = click(point)
                        Check.expect(picked == [selected], "selected \(selected), \(name) \(point): expected [\(selected)], picked \(picked)")
                    }
                    for (index, y) in [(selected - 1, frame.minY - 3), (selected + 1, frame.maxY + 3)] where model.rows.indices.contains(index) {
                        let picked = click(NSPoint(x: frame.midX, y: y))
                        Check.expect(picked == [index], "selected \(selected), past the grown row at y \(y): expected [\(index)], picked \(picked)")
                    }
                    panel.hide()
                }
            }

            static func cellClicks() {
                for selected in model.rows.indices {
                    let (panel, click) = clicker(model, selected)
                    for index in model.rows.indices {
                        guard let slot = panel.view.rowFrame(index) else { continue }
                        for point in [NSPoint(x: slot.midX, y: slot.midY), NSPoint(x: slot.minX + 1.5, y: slot.midY)] {
                            let picked = click(point)
                            Check.expect(picked == [index], "selected \(selected), click in slot \(index): picked \(picked)")
                        }
                    }
                    panel.hide()
                }
            }

            static func accessibility() {
                for (name, model) in [("command", Fixtures.commandPanel()), ("icons", Fixtures.iconPanel()), ("twoLine", Fixtures.twoLinePanel())] {
                    for selected in Set([0, 1, model.rows.count - 1]).sorted() {
                        let view = Whole.sized(model, selected)
                        let elements = (view.accessibilityChildren() ?? []).compactMap { $0 as? NSAccessibilityElement }
                            .filter { $0.accessibilityRole() == .row }
                        Check.expect(elements.count == model.rows.count, "\(name): \(elements.count) row elements")
                        for (index, element) in elements.enumerated() where model.rows.indices.contains(index) {
                            let tag = "\(name) selected \(selected) element \(index)"
                            Check.expect(element.accessibilityLabel() == PanelAccessibility.label(model.rows[index]), "\(tag): label \(element.accessibilityLabel() ?? "nil")")
                            var seen = element.accessibilityFrameInParentSpace()
                            seen.origin.y = view.bounds.height - seen.maxY
                            let room = seen.insetBy(dx: -1, dy: -1)
                            for (part, frame) in Whole.everything(view, index) { Check.expect(room.contains(frame), "\(tag) \(seen) misses the \(part) \(frame)") }
                            if index == selected, let row = view.rowFrame(index), let selection = view.selectionFrame {
                                let grown = NSRect(x: selection.minX, y: row.midY - 1.12 * row.height / 2, width: selection.width, height: 1.12 * row.height)
                                Check.expect(room.contains(grown), "\(tag) \(seen) does not enclose the grown background \(grown)")
                            }
                            Check.inside(seen, view.bounds, "\(tag) in the panel")
                        }
                    }
                }
            }
        }

        """#
}
