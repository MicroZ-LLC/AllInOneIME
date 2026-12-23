enum SuggestionGrayChild {
    static let source = #"""

extension WV {
    static let inkScale: CGFloat = 3

    static func gray(_ parts: [String]) {
        switch (parts.first, parts.count) {
        case ("colour", 1): for name in ["light", "dark"] { look(name).performAsCurrentDrawingAppearance { say(name, inkParts(.suggestionGray)) } }
        case ("ghost", 3): ghostInk(look(parts[1]), ground: page(parts[2]))
        case ("offer", 3): offerInk(first: look(parts[1]), then: look(parts[2]))
        default: fail("unknown gray \(parts)")
        }
    }

    static func look(_ name: String) -> NSAppearance {
        guard ["light", "dark"].contains(name), let look = NSAppearance(named: name == "dark" ? .darkAqua : .aqua) else { fail("no appearance \(name)") }
        return look
    }

    static func page(_ hex: String) -> NSColor {
        guard hex.count == 6, let value = Int(hex, radix: 16) else { fail("no colour \(hex)") }
        return NSColor(srgbRed: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }

    static func inkParts(_ color: NSColor?) -> String {
        guard let color = color?.usingColorSpace(.sRGB) else { return "none" }
        return [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent].map { "\(Double($0))" }.joined(separator: " ")
    }

    static func drawn(_ size: NSSize, on ground: NSColor, in look: NSAppearance, _ draw: () -> Void) -> NSBitmapImageRep {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width * inkScale)), pixelsHigh: Int(ceil(size.height * inkScale)),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0)?.retagging(with: .sRGB),
              let context = NSGraphicsContext(bitmapImageRep: rep) else { fail("no bitmap") }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: inkScale, y: inkScale)
        look.performAsCurrentDrawingAppearance {
            ground.setFill()
            NSRect(origin: .zero, size: size).fill()
            draw()
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    static func farthest(from ground: NSColor, in area: NSRect, of rep: NSBitmapImageRep) -> String {
        func parts(_ color: NSColor) -> [CGFloat] { [color.redComponent, color.greenComponent, color.blueComponent] }
        guard let ground = ground.usingColorSpace(.sRGB) else { fail("no ground") }
        let columns = max(Int(area.minX * inkScale), 0)..<min(Int(ceil(area.maxX * inkScale)), rep.pixelsWide)
        let rows = max(Int(area.minY * inkScale), 0)..<min(Int(ceil(area.maxY * inkScale)), rep.pixelsHigh)
        guard !columns.isEmpty, !rows.isEmpty else { fail("nothing to look at in \(area)") }
        var found = ground, distance: CGFloat = 0
        for x in columns {
            for y in rows {
                guard let color = rep.colorAt(x: x, y: rep.pixelsHigh - 1 - y) else { continue }
                let away = zip(parts(color), parts(ground)).map { abs($0 - $1) }.reduce(0, +)
                if away > distance { (found, distance) = (color, away) }
            }
        }
        return inkParts(found)
    }

    static func ghostInk(_ look: NSAppearance, ground: NSColor) {
        let view = GhostView(frame: .zero)
        view.text = "next Tuesday at nine"
        view.font = .systemFont(ofSize: 20)
        view.baseline = 10
        view.frame = NSRect(x: 0, y: 0, width: view.fittingSize.width + 4, height: view.fittingSize.height + 14)
        let rep = drawn(view.bounds.size, on: ground, in: look) { view.draw(view.bounds) }
        let width = (view.text as NSString).size(withAttributes: [.font: view.font]).width, height = view.font.capHeight
        let cap = NSRect(x: width + 6, y: view.baseline + height / 2 - 2, width: view.chrome - 8, height: 4)
        say("text", farthest(from: ground, in: NSRect(x: 0, y: view.baseline, width: width, height: height), of: rep))
        say("tab", farthest(from: ground, in: cap.insetBy(dx: 3, dy: 0), of: rep))
        say("cap", farthest(from: ground, in: NSRect(x: cap.minX, y: cap.minY, width: 1.5, height: cap.height), of: rep))
        say("page", farthest(from: ground, in: NSRect(x: 0, y: view.bounds.maxY - 2, width: width, height: 1), of: rep))
    }

    static func offerInk(first: NSAppearance, then: NSAppearance) {
        let label = OfferLabel(text: "Accept the meeting on Thursday at half past nine", lineHeight: 20)
        var size = NSSize.zero
        first.performAsCurrentDrawingAppearance { size = NSSize(width: label.size.width, height: label.size.height + 4) }
        let bounds = NSRect(origin: .zero, size: size)
        _ = drawn(size, on: .windowBackgroundColor, in: first) { label.draw(in: bounds) }
        let rep = drawn(size, on: .windowBackgroundColor, in: then) { label.draw(in: bounds) }
        guard let chip = rep.colorAt(x: Int(14 * inkScale), y: rep.pixelsHigh / 2)?.usingColorSpace(.sRGB) else { fail("no chip") }
        say("ground", inkParts(chip))
        say("text", farthest(from: chip, in: NSRect(x: size.width * 0.4, y: size.height / 2 - 3, width: size.width * 0.2, height: 6), of: rep))
        say("tab", farthest(from: chip, in: NSRect(x: size.width - 29, y: size.height / 2 - 2, width: 17, height: 4), of: rep))
    }
}
"""#
}
