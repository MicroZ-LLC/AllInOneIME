import Testing

extension ChatPanelLayoutTests {
    static let looks = ["light", "dark", "light glass", "dark glass"]

    @Test(arguments: ChatPanelLayoutTests.looks)
    func behindTheNameOfTheEarlierRoundOnlyTheGroundIsSeen(look: String) throws {
        try Self.run("behind", look)
    }

    @Test(arguments: ChatPanelLayoutTests.looks)
    func belowTheNameOfTheEarlierRoundTheRowsFadeIn(look: String) throws {
        try Self.run("fade", look)
    }

    @Test(arguments: ChatPanelLayoutTests.looks)
    func withOneRoundTheRowsFadeInFromTheirUpperEdge(look: String) throws {
        try Self.run("one", look)
    }

    @Test(arguments: ChatPanelLayoutTests.looks)
    func scrolledToTheVeryTopNothingOfTheRowsIsHidden(look: String) throws {
        try Self.run("top", look)
    }
}

enum EarlierRoundChild {
    static let source = #"""
    import AllInOneIMECore
    import AppKit

    struct PartLook: CandidateChatLook {
        var rows = true, fade = true, marks = true
        let base = ChatPanelLook()
        var labelColumn: CGFloat { base.labelColumn }
        func header(_ view: CandidateView, _ chat: PanelModel.Chat) -> NSAttributedString { base.header(view, chat) }
        func layoutRow(_ view: CandidateView, _ row: PanelModel.Row, top: CGFloat, inset: CGFloat) -> (layout: CandidateView.RowLayout, width: CGFloat) {
            base.layoutRow(view, row, top: top, inset: inset)
        }
        func layoutInput(_ view: CandidateView, top: CGFloat, inset: CGFloat) -> (bottom: CGFloat, width: CGFloat)? {
            base.layoutInput(view, top: top, inset: inset)
        }
        func fit(_ view: CandidateView, height: CGFloat, rowsTop: CGFloat, rowsBottom: CGFloat, width: CGFloat) {
            base.fit(view, height: height, rowsTop: rowsTop, rowsBottom: rowsBottom, width: width)
        }
        func drawRow(_ view: CandidateView, _ row: PanelModel.Row, index: Int, layout: CandidateView.RowLayout, dark: Bool) {
            if rows { base.drawRow(view, row, index: index, layout: layout, dark: dark) }
        }
        func drawField(_ view: CandidateView, dark: Bool) { base.drawField(view, dark: dark) }
        func beginFade(_ view: CandidateView) -> Bool {
            NSGraphicsContext.current?.cgContext.setShouldSmoothFonts(false)
            return fade && base.beginFade(view)
        }
        func endFade(_ view: CandidateView, _ begun: Bool) { if fade { base.endFade(view, begun) } }
        func drawMarks(_ view: CandidateView, dark: Bool) { if marks { base.drawMarks(view, dark: dark) } }
        func mouse(_ view: CandidateView, _ event: NSEvent?) -> Bool { base.mouse(view, event) }
    }

    struct Picture {
        static let density = 2
        let pixels: [UInt32]
        let perRow: Int, wide: Int, high: Int

        @MainActor init(_ view: CandidateView, _ look: PartLook) {
            CandidateView.chatLook = look
            (wide, high) = (Int(view.bounds.width) * Self.density, Int(view.bounds.height) * Self.density)
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                             isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32),
                  let data = rep.bitmapData else { ChatMain.stop("no bitmap") }
            rep.size = view.bounds.size
            data.update(repeating: 0, count: rep.bytesPerRow * high)
            view.effectiveAppearance.performAsCurrentDrawingAppearance { view.cacheDisplay(in: view.bounds, to: rep) }
            perRow = rep.bytesPerRow / 4
            let count = perRow * high
            pixels = (rep.bitmapData ?? data).withMemoryRebound(to: UInt32.self, capacity: count) { Array(UnsafeBufferPointer(start: $0, count: count)) }
        }

        func ink(_ ground: Picture, _ x: Int, _ y: Int) -> Int {
            var one = pixels[y * perRow + x], other = ground.pixels[y * perRow + x], most = 0
            while one != other {
                most = max(most, abs(Int(one & 0xFF) - Int(other & 0xFF)))
                (one, other) = (one >> 8, other >> 8)
            }
            return most
        }

        func inked(_ ground: Picture, _ columns: Range<Int>, _ rows: Range<Int>, over least: Int = 2) -> Int {
            var found = 0
            for y in rows { for x in columns where ink(ground, x, y) > least { found += 1 } }
            return found
        }
    }

    @MainActor struct UpperEdge {
        let drawn: Picture, rows: Picture, named: Picture, ground: Picture
        let top: Int, right: Int, near: Range<Int>, full: Int
        let name: (columns: Range<Int>, rows: Range<Int>)?

        init(_ view: CandidateView, _ empty: CandidateView) {
            let drawn = Picture(view, PartLook()), rows = Picture(view, PartLook(fade: false, marks: false))
            let named = Picture(empty, PartLook(rows: false, fade: false)), ground = Picture(empty, PartLook(rows: false, fade: false, marks: false))
            let density = CGFloat(Picture.density), fade = CandidateView.ChatMetrics.fadeHeight
            guard let start = view.rowsClip?.minY ?? view.rowFrame(0)?.minY, named.pixels.count == drawn.pixels.count else { ChatMain.stop("no rows") }
            let top = Int((start * density).rounded()), right = Int(((view.bounds.width - CandidateView.Metrics.padding) * density).rounded())
            let near = top..<min(top + Int(((fade + 12) * density).rounded()), drawn.high)
            var box: (left: Int, right: Int, top: Int, bottom: Int)?
            for y in near {
                for x in 0..<right where named.ink(ground, x, y) > 2 {
                    box = box.map { (min($0.left, x), max($0.right, x), min($0.top, y), max($0.bottom, y)) } ?? (x, x, y, y)
                }
            }
            (self.drawn, self.rows, self.named, self.ground) = (drawn, rows, named, ground)
            (self.top, self.right, self.near, full) = (top, right, near, Int((fade * density).rounded(.up)))
            name = box.map { ($0.left..<$0.right + 1, $0.top..<$0.bottom + 1) }
        }
    }

    extension ChatMain {
        @MainActor static func stop(_ message: String) -> Never {
            print("FAIL: \(message)")
            exit(1)
        }

        @MainActor static func earlierRound(_ scenario: String, _ look: String) {
            switch scenario {
            case "behind": behindTheName(look)
            case "fade": belowTheName(look)
            case "one": oneRound(look)
            default: veryTop(look)
            }
        }

        @MainActor static func shown(_ model: PanelModel, _ look: String) -> CandidateView {
            let view = CandidateView()
            view.appearance = NSAppearance(named: look.hasPrefix("dark") ? .darkAqua : .aqua)
            view.drawsBackground = !look.hasSuffix("glass")
            view.screenHeight = 900
            view.model = model
            view.frame = NSRect(origin: .zero, size: view.contentSize)
            return view
        }

        @MainActor static func scrolled(_ model: PanelModel, _ look: String, places: Int = 40, _ see: (CGFloat, UpperEdge) -> Void) {
            var unchosen = model
            unchosen.highlighted = nil
            let view = shown(model, look), empty = shown(unchosen, look)
            guard view.bounds == empty.bounds, view.overflow == empty.overflow else { stop("\(look): the panel without its rows has another size") }
            for shift in Array(stride(from: view.overflow, to: 0, by: -7).prefix(places)) + [0] {
                for each in [view, empty] { each.scrollRows(by: shift - each.rowsShift) }
                guard abs(view.rowsShift - shift) < 0.01, abs(empty.rowsShift - shift) < 0.01 else { stop("\(look): not scrolled to \(shift)") }
                autoreleasepool { see(shift, UpperEdge(view, empty)) }
            }
        }

        @MainActor static func behindTheName(_ look: String) {
            for chosen in [nil, chat(rounds: 3).rows.lastIndex { $0.compact }] {
                var places = 0, crowded = 0, seen: [String] = []
                scrolled(chat(rounds: 3, highlighted: chosen), look) { shift, edge in
                    guard shift > 0.5 else { return }
                    guard let name = edge.name else { return expect(false, "\(look): no name of an earlier round at \(shift)") }
                    let band = edge.top..<name.rows.upperBound
                    let left = edge.rows.inked(edge.ground, 0..<name.columns.lowerBound, band, over: 40)
                    let right = edge.rows.inked(edge.ground, name.columns.upperBound..<edge.right, band, over: 40)
                    places += 1
                    if left > 20 && right > 20 { crowded += 1 }
                    let through = edge.drawn.inked(edge.named, 0..<edge.drawn.wide, band)
                    if through > 0 { seen.append("\(through) pixels at \(shift)") }
                }
                expect(crowded >= 8, "\(look): too few places with text left and right of the name: \(crowded) of \(places)")
                expect(seen.isEmpty, "\(look), \(chosen == nil ? "nothing" : "a row") chosen: the rows are seen behind the name "
                       + "at \(seen.count) of \(places) places: \(seen.prefix(3))")
            }
        }

        @MainActor static func shares(_ model: PanelModel, _ look: String, named: Bool) -> (shares: [Double], band: Int, full: Int) {
            var kept: [Int] = [], whole: [Int] = [], band = 0, full = 0
            scrolled(model, look) { shift, edge in
                guard shift > 0.5 else { return }
                expect((edge.name != nil) == named, "\(look): \(named ? "no name" : "a name") of an earlier round at \(shift)")
                if kept.isEmpty { (kept, whole) = (Array(repeating: 0, count: edge.near.count), Array(repeating: 0, count: edge.near.count)) }
                (band, full) = (max(band, (edge.name?.rows.upperBound ?? edge.top) - edge.top), edge.full)
                for (place, y) in edge.near.enumerated() {
                    for x in 0..<edge.right where edge.name?.columns.contains(x) != true {
                        let ink = edge.rows.ink(edge.ground, x, y)
                        guard ink > 2 else { continue }
                        whole[place] += ink
                        kept[place] += edge.drawn.ink(edge.named, x, y)
                    }
                }
            }
            guard full > 0, whole.allSatisfy({ $0 > 3000 }) else { stop("\(look): no text at some distance from the upper edge: \(whole)") }
            let told = zip(kept, whole).map { Double($0) / Double($1) }, below = told[full...].reduce(0, +) / Double(told.count - full)
            expect(below > 0.75 && below < 1.25, "\(look): below the fade the rows are not whole: \(below)")
            return (told.map { $0 / below }, band, full)
        }

        @MainActor static func fadesIn(_ shares: [Double], from first: Int, full: Int, _ look: String) {
            let told = shares.map { String(format: "%.2f", $0) }.joined(separator: " ")
            let fading = shares[first..<full], next = shares[(first + 1)...]
            expect(fading.filter { $0 > 0.02 && $0 < 0.98 }.count >= 3, "\(look): no fade below \(first): \(told)")
            expect(zip(shares[first...], next).allSatisfy { $1 > $0 - 0.03 }, "\(look): the rows grow weaker again below \(first): \(told)")
            expect(shares[full...].allSatisfy { abs($0 - 1) < 0.07 }, "\(look): the rows are not whole from \(full) on: \(told)")
        }

        @MainActor static func belowTheName(_ look: String) {
            let found = shares(chat(rounds: 3), look, named: true)
            guard found.band > 0, found.band < found.full else { stop("\(look): the name ends at \(found.band), the fade at \(found.full)") }
            fadesIn(found.shares, from: found.band, full: found.full, look)
        }

        @MainActor static func oneRound(_ look: String) {
            let found = shares(chat(rounds: 1, long: true), look, named: false)
            expect(found.shares.allSatisfy { $0 > 0.1 }, "\(look): one round, its text is hidden: \(found.shares.prefix(found.full))")
            fadesIn(found.shares, from: 0, full: found.full, look)
        }

        @MainActor static func veryTop(_ look: String) {
            for count in [1, 3] {
                scrolled(chat(rounds: count), look, places: 0) { _, edge in
                    expect(edge.name == nil, "\(look), \(count) rounds: a name of an earlier round at the very top")
                    expect(edge.rows.inked(edge.ground, 0..<edge.right, edge.near, over: 40) > 100, "\(look), \(count) rounds: no text at the very top")
                    let changed = edge.drawn.inked(edge.rows, 0..<edge.right, edge.near)
                    expect(changed == 0, "\(look), \(count) rounds: \(changed) pixels of the rows are changed at the very top")
                }
            }
        }
    }
    """#
}
