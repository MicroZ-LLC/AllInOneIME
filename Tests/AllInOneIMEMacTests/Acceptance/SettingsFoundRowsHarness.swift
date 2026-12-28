enum SettingsFoundRowsHarness {
    static let swift = #"""

extension NamesChild {
    struct Picture {
        static let ring: [Int] = [0x5B, 0x50, 0xC8]
        static let near = 14, thickest: CGFloat = 5
        nonisolated(unsafe) static var stride: CGFloat = 4
        nonisolated(unsafe) static var shortest = 6

        let bytes: [UInt8]
        let wide: Int
        let high: Int
        let scale: CGFloat

        @MainActor
        init?(_ window: NSWindow) {
            guard let view = window.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
            view.cacheDisplay(in: view.bounds, to: rep)
            guard let image = rep.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard let data = context.data else { return nil }
            bytes = Array(UnsafeRawBufferPointer(start: data, count: image.width * image.height * 4))
            (wide, high, scale) = (image.width, image.height, CGFloat(image.width) / view.bounds.width)
        }

        func isRing(_ column: Int, _ row: Int) -> Bool {
            let start = (row * wide + column) * 4
            return abs(Int(bytes[start]) - Self.ring[0]) <= Self.near && abs(Int(bytes[start + 1]) - Self.ring[1]) <= Self.near
                && abs(Int(bytes[start + 2]) - Self.ring[2]) <= Self.near
        }

        func runs(_ row: Int) -> [ClosedRange<CGFloat>] {
            let step = max(1, Int(Self.stride * scale))
            var runs: [ClosedRange<CGFloat>] = [], first: Int?, count = 0
            for column in Swift.stride(from: 0, to: wide + step, by: step) {
                if column < wide, isRing(column, row) {
                    first = first ?? column
                    count += 1
                    continue
                }
                if let first, count >= Self.shortest { runs.append(CGFloat(first) / scale...CGFloat(column - step) / scale) }
                (first, count) = (nil, 0)
            }
            return runs
        }

        func edges() -> [NSRect] {
            var edges: [NSRect] = []
            for row in 0..<high {
                let y = CGFloat(high - row - 1) / scale
                for run in runs(row) {
                    let line = NSRect(x: run.lowerBound, y: y, width: run.upperBound - run.lowerBound, height: 1 / scale)
                    let above = edges.firstIndex { abs($0.minY - line.maxY) < 0.01 && $0.minX < line.maxX && $0.maxX > line.minX }
                    if let above { edges[above] = edges[above].union(line) } else { edges.append(line) }
                }
            }
            return edges.filter { $0.height <= Self.thickest }
        }
    }

    static func ringed(_ window: NSWindow) -> [NSRect] {
        var last: [NSRect]?
        let deadline = Date().addingTimeInterval(5)
        pump(0.5)
        while Date() < deadline {
            let now = Picture(window)?.edges() ?? []
            if now == last { return now }
            last = now
            pump(0.2)
        }
        return last ?? []
    }

    static func tellRing(_ place: String, _ window: NSWindow) {
        let edges = ringed(window), all = edges.dropFirst().reduce(edges.first ?? .zero) { $0.union($1) }
        inOrder("ring.\(place).edges", edges.map(NSStringFromRect))
        tell("ring.\(place).texts", everything(window).flatMap { node -> [String] in
            guard let frame = (ax(node, "accessibilityFrame") as? NSValue)?.rectValue, !frame.isEmpty else { return [] }
            let shown = window.convertFromScreen(frame)
            return all.contains(NSPoint(x: shown.midX, y: shown.midY)) ? words(node) : []
        })
    }

    static let foundRows: [(name: String, ai: AIChoice, spots: [SettingsSpot])] = [
        ("key", .provider(.anthropic), [.model, .apiKey]), ("bedrock", .provider(.bedrock), [.model, .awsProfile]),
        ("words", .provider(.anthropic), [.personalDictionaries, .englishWords, .removedCandidates]),
        ("advanced", .provider(.anthropic), [.rimeFolder, .configFile]),
    ]

    static func foundRowsOnTheirPages() {
        for (name, ai, spots) in foundRows {
            guard let page = spots.first?.destination else { continue }
            let model = everySetting(ai)
            inOrder("ring.\(name).offered", spots.map { "\($0.isShown(model.config) && $0.destination == page)" })
            let window = window(SettingsView(model: model, page: page, assistant: AssistantModel()), NSSize(width: 900, height: 1600))
            _ = settled(window)
            tellRing("\(name).none", window)
            for (step, spot) in (spots + spots.reversed().dropFirst()).enumerated() {
                model.point(at: spot)
                tellRing("\(name).\(step).\(spot.rawValue)", window)
            }
            close(window)
            for spot in spots {
                let model = everySetting(ai)
                model.point(at: spot)
                let opened = self.window(SettingsView(model: model, page: spot.destination, assistant: AssistantModel()), NSSize(width: 900, height: 480))
                _ = settled(opened)
                tellRing("\(name).opened.\(spot.rawValue)", opened)
                close(opened)
            }
        }
    }

    static let heights: [(size: String, height: CGFloat)] = [("tall", 1600), ("small", 480)]

    static func search(_ title: String, _ place: String, _ model: SettingsModel, _ height: CGFloat, then more: (NSWindow) -> Void = { _ in }) {
        let window = window(SettingsView(model: model, page: .general, assistant: AssistantModel(), query: title),
                            NSSize(width: 900, height: height), visible: true)
        _ = settled(window)
        tellRing("\(place).before", window)
        press(spoken(title, in: window).first ?? title, in: window, then: "\(place).page")
        tellRing(place, window)
        more(window)
        close(window)
    }

    static func foundHeadings() {
        let kept = (Picture.stride, Picture.shortest), english = language == "en"
        (Picture.stride, Picture.shortest) = (2, 10)
        defer { (Picture.stride, Picture.shortest) = kept }
        let library = english ? "Plugin Library" : "插件库", own = english ? "My commands" : "我的命令"
        for (size, height) in heights {
            let full = everySetting(.provider(.anthropic))
            search(library, "heading.library.\(size)", full, height) { window in
                full.point(at: .customCommands)
                tellRing("heading.library.\(size).own", window)
                full.point(at: .plugins)
                tellRing("heading.library.\(size).again", window)
            }
            search(own, "heading.own.\(size)", everySetting(.provider(.anthropic)), height)
            let bare = everySetting(.provider(.anthropic))
            bare.showLibrary(nil, status: [:])
            for addon in Addon.all { bare.setAddon(addon.id, installed: true) }
            search(library, "heading.nothing.\(size)", bare, height)
        }
    }
}

"""#
}
