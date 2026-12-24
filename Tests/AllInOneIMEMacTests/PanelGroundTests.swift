import Foundation
import Testing
@testable import AllInOneIMEMac

struct PanelGroundTests {
    @Test func theBaseLeavesHalfOfTheMaterialInLight() {
        #expect(PanelGround.base(dark: false).alpha <= 0.5 && PanelGround.base(dark: true).alpha == 0.75)
        let light = PanelGround.behindText(dark: false, seesThrough: true).map(\.red)
        #expect(light.min().map { $0 > 0.84 } == true && light.max() == 0.995, "\(light)")
        #expect(PanelGround.behindText(dark: false, seesThrough: false) == [PanelGround.gray(0.995)])
    }

    @Test func theSmallTextOfThePanelReadsOverEveryWindow() throws { try PanelGroundChild.child.run("inks") }

    @Test func aChangedWordIsGreenWithNoLineAndTheRestIsNot() throws { try PanelGroundChild.child.run("changed") }

    @Test func fiveCandidatesWithTheirPinyinTakeOneLineAPageInTheSameColumns() throws { try PanelGroundChild.child.run("rows") }

    @Test func movingThroughTheOpenRowsMovesNoCell() throws { try PanelGroundChild.child.run("still") }
}

private enum PanelGroundChild {
    static let child = DockMagnifyChild(name: "ground", scenarios: [
        ("inks", "Ground.inks()"), ("changed", "Ground.changed()"), ("rows", "Ground.rows()"), ("still", "Ground.still()")], body: body)

    static let body = #"""
        @MainActor enum Ground {
            static func unit(_ color: NSColor) -> [Double] {
                let rgb = color.usingColorSpace(.sRGB) ?? .gray
                return [rgb.redComponent, rgb.greenComponent, rgb.blueComponent, rgb.alphaComponent].map(Double.init)
            }
            static func over(_ color: NSColor, _ ground: [Double], _ alpha: Double? = nil) -> [Double] {
                let top = unit(color), share = alpha ?? top[3]
                return (0..<3).map { top[$0] * share + ground[$0] * (1 - share) }
            }
            static func contrast(_ ink: NSColor, _ ground: [Double]) -> Double {
                func luminance(_ rgb: [Double]) -> Double {
                    let linear = rgb.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
                    return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
                }
                let a = luminance(over(ink, ground)), b = luminance(ground)
                return (max(a, b) + 0.05) / (min(a, b) + 0.05)
            }

            static func inks() {
                guard !CandidateView.increasesContrast, !CandidateView.reducesTransparency else { return }
                for dark in [false, true] {
                    guard let appearance = NSAppearance(named: dark ? .darkAqua : .aqua) else { continue }
                    let view = CandidateView()
                    view.appearance = appearance
                    appearance.performAsCurrentDrawingAppearance {
                        for glass in dark ? [0.1, 0.29] : [0.698, 0.965] { inks(view, over: [glass, glass, glass], dark: dark) }
                    }
                }
            }

            static func inks(_ view: CandidateView, over glass: [Double], dark: Bool) {
                let palette = CandidateView.palette(appearance: view.effectiveAppearance, increaseContrast: false)
                view.palette = palette
                guard let base = CandidateView.glassGround(dark: dark) else { return Check.expect(false, "no base") }
                let ground = over(base, glass), chosen = over(palette.selectedFill, ground), hovered = over(CandidateView.hoverFill(dark: dark), ground)
                let keycap = NSColor(white: dark ? 1 : 0, alpha: dark ? 0.1 : 0.06)
                func reads(_ name: String, _ ink: NSColor, _ behind: [Double]) {
                    let ratio = contrast(ink, behind)
                    Check.expect(ratio >= 4.5, "\(dark ? "dark" : "light") \(name) over \(glass[0]): \(ratio):1")
                }
                reads("quiet", CandidateView.quietNow, ground)
                reads("hovered comment", palette.rowComment, hovered)
                reads("number", palette.pillNumber, over(keycap, ground))
                reads("hovered number", palette.pillNumber, over(keycap, hovered))
                reads("chosen comment", palette.selectedComment, chosen)
                reads("chosen action", palette.selectedInk, chosen)
                reads("chosen action's key", palette.selectedInk, over(.controlAccentColor, chosen, dark ? 0.22 : 0.12))
                reads("chosen number", .white, over(palette.selectedKeycapFill, chosen))
                reads("warning", view.warningInk(selected: false), hovered)
                reads("chosen warning", view.warningInk(selected: true), chosen)
                reads("changed word", view.changedInk(selected: false), hovered)
                reads("chosen changed word", view.changedInk(selected: true), chosen)
                reads("error", CandidateView.errorInk, ground)
                for tint in ["", "POLISH", "CONCISE", "FORMAL"] {
                    for selected in [false, true] {
                        let tag = view.tagColors(tint, selected: selected, dark: dark)
                        reads("tag \(tint) \(selected)", tag.ink, over(tag.fill, selected ? chosen : ground))
                    }
                }
            }

            static func greens(_ marks: PanelModel.RowMarks?, dark: Bool, chosen: Bool) -> Int {
                var row = PanelModel.Row(label: "1", text: "see you on Wednesday then", kind: .translation)
                row.marks = marks
                let other = PanelModel.Row(label: "2", text: "other", kind: .translation), view = CandidateView()
                view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                view.model = PanelModel(rows: [row, other], highlighted: chosen ? 0 : 1)
                view.frame = NSRect(origin: .zero, size: view.contentSize)
                guard let text = view.rowLayouts.first?.textFrame, let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return -1 }
                view.cacheDisplay(in: view.bounds, to: picture)
                let scale = CGFloat(picture.pixelsWide) / view.bounds.width
                var found = 0
                for x in Int(text.minX * scale)..<Int(text.maxX * scale) {
                    for y in Int(text.minY * scale)..<Int(text.maxY * scale) {
                        guard let color = picture.colorAt(x: x, y: y)?.usingColorSpace(.sRGB), color.alphaComponent > 0.5 else { continue }
                        if color.greenComponent > color.redComponent + 0.2, color.greenComponent > color.blueComponent + 0.15 { found += 1 }
                    }
                }
                return found
            }

            static func changed() {
                for dark in [false, true] {
                    for chosen in [false, true] {
                        let name = "\(dark ? "dark" : "light"), \(chosen ? "chosen" : "not chosen")"
                        let marked = greens(PanelModel.RowMarks(changed: [11..<20]), dark: dark, chosen: chosen)
                        let plain = greens(nil, dark: dark, chosen: chosen)
                        Check.expect(marked > 20 && plain == 0, "\(name): \(marked) green pixels with a changed word, \(plain) without")
                    }
                }
                let view = CandidateView(), text = NSMutableAttributedString(string: "see you then")
                view.colorChanges(text, of: "see you then", marks: PanelModel.RowMarks(changed: [0..<3]), selected: false)
                let line = text.attribute(.underlineStyle, at: 0, effectiveRange: nil)
                let after = text.attribute(.foregroundColor, at: 4, effectiveRange: nil)
                Check.expect(line == nil && after == nil, "only the changed word has a color, and no line")
            }

            static func open(_ current: Int, pages: ClosedRange<Int> = 0...4, comment: String = "［yi］") -> PanelModel {
                let texts = ["一", "以", "已", "意", "衣", "亿", "易", "依", "义", "异", "疑", "议", "医", "伊", "移"]
                var model = PanelModel(rows: [], highlighted: 0, input: PanelModel.Input(text: "yi", caret: 2), footer: "← → move", horizontal: true)
                for page in pages {
                    let start = model.rows.count
                    for index in 0..<5 {
                        let emoji = page == 0 && index == 1
                        model.rows.append(PanelModel.Row(label: page == current ? "\(index + 1)" : "", text: emoji ? "1️⃣" : texts[(page * 5 + index) % texts.count],
                                                         comment: emoji ? "" : comment, kind: .candidate))
                    }
                    model.lines.append(start..<model.rows.count)
                }
                let line = current - pages.lowerBound
                (model.line, model.highlighted) = (line, line * 5)
                return model
            }

            static func shown(_ model: PanelModel, _ view: CandidateView) -> [[NSRect]] {
                view.model = model
                return model.lines.map { page in page.compactMap { view.rowFrame($0) } }
            }

            static func rows() {
                for (comment, lines) in [("［yi］", 1), ("［shi］", 1), ("［zhuang］", 2)] {
                    let pages = shown(open(1, comment: comment), CandidateView()).filter { !($0.first?.isEmpty ?? true) }
                    let first = pages.first?.map(\.minX) ?? []
                    for (index, page) in pages.enumerated() {
                        Check.expect(Set(page.map(\.minY)).count == lines, "\(comment) page \(index) isn't on \(lines): \(page)")
                        Check.expect(page.map(\.minX) == first, "\(comment) page \(index)'s columns \(page.map(\.minX)) aren't \(first)")
                    }
                }
            }

            static func still() {
                let view = CandidateView()
                let before = shown(open(0), view)
                for current in 1...4 {
                    Check.expect(shown(open(current), view) == before, "page \(current) current moves a cell")
                }
                let slid = shown(open(5, pages: 1...5), view)
                Check.expect(slid.first?.map(\.minX) == before.first?.map(\.minX), "the next pages move the columns: \(slid.first ?? [])")
            }
        }

        """#
}
