enum SettingsChipsChild {
    static let child = RuleChild(of: "SettingsChips.swift", program: program)

    static let program = #"""
    import AllInOneIMECore
    import AppKit
    import SwiftUI

    \#(RuleChild.reporting)

    struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
        mutating func point(_ range: ClosedRange<Int>) -> CGFloat { CGFloat(Int.random(in: range, using: &self)) }
    }

    func rows(_ widths: [[CGFloat]], spacing: CGFloat = 6, height: CGFloat = 20) -> [CGRect] {
        widths.enumerated().flatMap { line, widths -> [CGRect] in
            var x: CGFloat = 0
            return widths.map { width in
                defer { x += width + spacing }
                return CGRect(x: x, y: CGFloat(line) * (height + spacing), width: width, height: height)
            }
        }
    }

    \#(lines)
    \#(drops)
    \#(names)

    run(lineScenarios.merging(dropScenarios) { $1 }.merging(nameScenarios) { $1 })
    """#

    private static let lines = #"""
    let examples: [String: (chips: [CGFloat], width: CGFloat, rows: [[CGFloat]])] = [
        "one-chip": ([50], 120, [[50]]),
        "two-lines": ([50, 60, 40, 30], 120, [[50, 60], [40, 30]]),
        "three-lines": ([70, 70, 70], 120, [[70], [70], [70]]),
        "just-fits": ([57, 57, 20], 120, [[57, 57], [20]]),
        "one-point-too-wide": ([57, 58], 120, [[57], [58]]),
        "as-wide-as-the-line": ([120, 10], 120, [[120], [10]]),
        "wider-first": ([200, 50, 40], 120, [[120], [50, 40]]),
        "wider-in-the-middle": ([50, 200, 40], 120, [[50], [120], [40]]),
        "wider-last": ([50, 40, 200], 120, [[50, 40], [120]]),
        "unlimited": ([50, 60, 40, 3_000, 30], .infinity, [[50, 60, 40, 3_000, 30]]),
    ]

    func fitsAround(_ frames: [CGRect], _ size: CGSize, width: CGFloat, _ when: String) {
        let around = frames.dropFirst().reduce(frames.first ?? .zero) { $0.union($1) }
        expect(size.width >= around.maxX - 0.001 && size.height >= around.maxY - 0.001, "\(when): the size \(size) doesn't hold all frames: \(around)")
        expect(size.width.isFinite && size.height.isFinite && size.width <= width + 0.001, "\(when): the size \(size) is past the width \(width)")
        for frame in frames { expect(frame.minX >= 0 && frame.maxX <= width + 0.001, "\(when): \(frame) goes past the width \(width)") }
    }

    let lineScenarios: [String: (String) -> Void] = [
        "example": { name in
            let example = examples[name]!, wanted = rows(example.rows)
            let laid = ChipLines.lines(example.chips.map { CGSize(width: $0, height: 20) }, width: example.width, spacing: 6)
            expect(laid.frames == wanted, "\(example.chips) in \(example.width): \(laid.frames), not \(wanted)")
            fitsAround(laid.frames, laid.size, width: example.width, name)
        },
        "no-chips": { _ in
            for width in [CGFloat.infinity, 120, 0] {
                let laid = ChipLines.lines([], width: width, spacing: 6)
                expect(laid.frames.isEmpty && laid.size == .zero, "no chips in \(width): \(laid)")
            }
        },
        "any-chips": { seed in
            var dice = Dice(state: UInt64(seed)!)
            for round in 0..<400 {
                let sizes = (0..<Int(dice.point(1...12))).map { _ in CGSize(width: dice.point(10...160), height: dice.point(16...30)) }
                let width = dice.point(40...260), spacing = dice.point(1...10)
                let laid = ChipLines.lines(sizes, width: width, spacing: spacing), when = "round \(round), \(sizes.map(\.width)) in \(width) by \(spacing)"
                expect(laid.frames.count == sizes.count, "\(when): \(laid.frames.count) frames for \(sizes.count) chips")
                guard laid.frames.count == sizes.count else { continue }
                fitsAround(laid.frames, laid.size, width: width, when)
                for (index, frame) in laid.frames.enumerated() {
                    let shown = min(sizes[index].width, width)
                    expect(frame.width == shown && frame.height == sizes[index].height, "\(when): chip \(index) is \(frame.size), it asked for \(sizes[index])")
                    guard index > 0 else {
                        expect(frame.origin == .zero, "\(when): the first chip is at \(frame.origin)")
                        continue
                    }
                    let before = laid.frames[index - 1], next = before.maxX + spacing, above = laid.frames[..<index].map(\.maxY).max()!
                    if next + shown <= width {
                        expect(frame.minX == next && frame.minY == before.minY, "\(when): chip \(index) fits after \(before) and is at \(frame.origin)")
                    } else {
                        expect(frame.minX == 0 && frame.minY >= above, "\(when): chip \(index) doesn't fit after \(before) and is at \(frame.origin)")
                    }
                }
            }
        },
    ]
    """#

    private static let drops = #"""
    let chips = rows([[50, 50, 50], [50, 50, 50], [50, 50, 50]], spacing: 10, height: 20)

    func drop(_ item: Character, among items: String, at point: CGPoint) -> String {
        String(ChipOrder.moved(item, in: Array(items), to: point) { other in items.firstIndex(of: other).map { chips[items.distance(from: items.startIndex, to: $0)] } })
    }

    let dropScenarios: [String: (String) -> Void] = [
        "drop": { told in
            let parts = told.split(separator: " ").map(String.init), items = parts[0]
            let point = CGPoint(x: Double(parts[2])!, y: Double(parts[3])!), order = drop(Character(parts[1]), among: items, at: point)
            expect(order == parts[4], "\(parts[1]) of \(items) dropped at \(point): \(order), not \(parts[4])")
        },
        "one-line": { _ in
            let items = Array("abcde"), widths: [CGFloat] = [50, 90, 30, 70, 40], frames = rows([widths])
            let frame = { (item: Character) in items.firstIndex(of: item).map { frames[$0] } }
            for item in items {
                for x in stride(from: CGFloat(-20), through: 340, by: 2.5) {
                    let others = items.filter { $0 != item }
                    var wanted = others
                    wanted.insert(item, at: others.filter { (frame($0)?.midX ?? .infinity) < x }.count)
                    let older = ChipOrder.moved(item, in: items, to: x) { frame($0)?.midX }
                    expect(older == wanted, "\(item) to x \(x), the older function: \(String(older)), not \(String(wanted))")
                    for y in [CGFloat(-500), -12, -1, 0, 1, 10, 19, 20, 21, 32, 500] {
                        let order = ChipOrder.moved(item, in: items, to: CGPoint(x: x, y: y), frame: frame)
                        expect(order == wanted, "\(item) to (\(x), \(y)): \(String(order)), not \(String(wanted))")
                    }
                }
            }
        },
        "any-lines": { seed in
            var dice = Dice(state: UInt64(seed)!)
            for round in 0..<600 {
                let items = Array(0..<Int(dice.point(2...12)))
                let sizes = items.map { _ in CGSize(width: dice.point(20...110), height: 20) }
                let frames = ChipLines.lines(sizes, width: dice.point(120...260), spacing: 6).frames, lines = Array(Set(frames.map(\.minY))).sorted()
                let line = [lines.randomElement(using: &dice)!, lines.first!, lines.last!][round % 3], item = items.randomElement(using: &dice)!
                let y = round % 3 == 0 ? line + dice.point(1...19) : round % 3 == 1 ? line - dice.point(1...200) : line + 20 + dice.point(1...200)
                let point = CGPoint(x: dice.point(-20...280), y: y), others = items.filter { $0 != item }
                var wanted = others.filter { frames[$0].minY < line } + others.filter { frames[$0].minY == line && frames[$0].midX < point.x }
                wanted.append(item)
                wanted += others.filter { !wanted.contains($0) }
                let order = ChipOrder.moved(item, in: items, to: point) { frames[$0] }
                expect(order == wanted, "round \(round): \(item) to \(point) among \(frames): \(order), not \(wanted)")
            }
        },
        "own-place": { seed in
            var dice = Dice(state: UInt64(seed)!)
            for round in 0..<100 {
                let items = Array(0..<Int(dice.point(2...12)))
                let frames = ChipLines.lines(items.map { _ in CGSize(width: dice.point(20...110), height: 20) }, width: dice.point(120...260), spacing: 6).frames
                for item in items {
                    let place = frames[item]
                    for point in [CGPoint(x: place.minX, y: place.minY), CGPoint(x: place.maxX, y: place.maxY), CGPoint(x: place.midX, y: place.midY),
                                  CGPoint(x: dice.point(Int(place.minX)...Int(place.maxX)), y: dice.point(Int(place.minY)...Int(place.maxY)))] {
                        let order = ChipOrder.moved(item, in: items, to: point) { frames[$0] }
                        expect(order == items, "round \(round): \(item) let go at \(point) on its own place \(place): \(order)")
                    }
                }
            }
        },
        "between": { _ in
            for item in "abcdef" {
                for x in stride(from: CGFloat(5), through: 165, by: 10) {
                    let upper = drop(item, among: "abcdef", at: CGPoint(x: x, y: 10)), lower = drop(item, among: "abcdef", at: CGPoint(x: x, y: 40))
                    for (y, wanted) in [(CGFloat(20.5), [upper]), (23, [upper]), (24.5, [upper]), (25, [upper, lower]), (25.5, [lower]), (27, [lower]), (29.5, [lower])] {
                        let order = drop(item, among: "abcdef", at: CGPoint(x: x, y: y))
                        expect(wanted.contains(order), "\(item) let go at (\(x), \(y)), the lines end at 20 and begin at 30: \(order), not \(wanted)")
                    }
                }
            }
        },
    ]
    """#

    private static let names = #"""
    @MainActor
    enum Shown {
        static let languages = ["Chinese", "English", "Japanese", "Korean", "Traditional Chinese", "French"]

        static func handles(_ view: NSView) -> [NSView] {
            (String(describing: type(of: view)) == "HandleView" ? [view] : []) + view.subviews.flatMap(handles)
        }

        static func texts(_ names: [String], note: String?, width: CGFloat?) -> [NSRect] {
            let list = SettingsChips(items: names, name: { $0 }, firstNote: note, reorder: { _ in }, remove: { _ in })
            let host = NSHostingView(rootView: width.map { AnyView(list.frame(width: $0, alignment: .leading)) } ?? AnyView(list.fixedSize()))
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.alphaValue = 0
            window.contentView = host
            window.orderBack(nil)
            defer { window.close() }
            let deadline = Date().addingTimeInterval(10)
            while handles(host).count < names.count || handles(host).contains(where: \.frame.isEmpty), Date() < deadline {
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            }
            return handles(host).map { host.convert($0.bounds, from: $0) }.sorted { abs($0.midY - $1.midY) > 4 ? $0.midY < $1.midY : $0.minX < $1.minX }
        }

        static func readInFull(_ told: String) {
            NSApplication.shared.setActivationPolicy(.accessory)
            let width = CGFloat(Double(told)!), font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
            for (names, note) in [(languages, "default"), (languages, nil), (Array(languages.prefix(2)), "default")] as [([String], String?)] {
                let labels = names.enumerated().map { $0.offset == 0 ? $0.element + (note.map { " · " + $0 } ?? "") : $0.element }
                let wide = texts(names, note: note, width: nil), narrow = texts(names, note: note, width: width), when = "\(names) in \(width)"
                expect(wide.count == names.count && narrow.count == names.count, "\(when): \(wide.count) and \(narrow.count) names shown")
                guard wide.count == names.count, narrow.count == names.count else { continue }
                expect(wide.last!.midY < wide[0].midY + 4, "\(when): with room for all they are on several lines: \(wide)")
                expect((narrow.last!.midY > narrow[0].midY + 10) == (wide.last!.maxX > width), "\(when): on the lines \(narrow), with room for all \(wide)")
                for (index, label) in labels.enumerated() {
                    let needed = (label as NSString).size(withAttributes: [.font: font]).width
                    expect(abs(wide[index].width - needed) < 3, "premise: \(label) takes \(needed), with room for all it has \(wide[index].width)")
                    expect(narrow[index].width > wide[index].width - 0.6, "\(when): \(label) is cut to \(narrow[index].width) of \(wide[index].width)")
                    expect(narrow[index].minX >= -0.5 && narrow[index].maxX <= width + 0.5, "\(when): \(label) goes past the width: \(narrow[index])")
                }
            }
        }
    }

    let nameScenarios: [String: (String) -> Void] = ["names": { width in MainActor.assumeIsolated { Shown.readInFull(width) } }]
    """#
}
