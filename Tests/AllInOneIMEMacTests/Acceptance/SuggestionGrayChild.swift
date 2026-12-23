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

    struct Drawing {
        let bytes: [UInt8], wide: Int, high: Int

        func parts(_ x: Int, _ y: Int) -> [CGFloat] {
            let at = ((high - 1 - y) * wide + x) * 4
            return bytes[at..<at + 3].map { CGFloat($0) / 255 }
        }
    }

    static func told(_ parts: [CGFloat]) -> String { (parts + [1]).map { "\(Double($0))" }.joined(separator: " ") }

    static func drawn(_ size: NSSize, on ground: NSColor, in look: NSAppearance, _ draw: () -> Void) -> Drawing {
        let wide = Int(ceil(size.width * inkScale)), high = Int(ceil(size.height * inkScale))
        var bytes = [UInt8](repeating: 0, count: wide * high * 4)
        bytes.withUnsafeMutableBytes { memory in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: memory.baseAddress, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fail("no bitmap") }
            context.scaleBy(x: inkScale, y: inkScale)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            look.performAsCurrentDrawingAppearance {
                ground.setFill()
                NSRect(origin: .zero, size: size).fill()
                draw()
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        return Drawing(bytes: bytes, wide: wide, high: high)
    }

    static func farthest(from ground: [CGFloat], in area: NSRect, of drawing: Drawing) -> String {
        let columns = max(Int(area.minX * inkScale), 0)..<min(Int(ceil(area.maxX * inkScale)), drawing.wide)
        let rows = max(Int(area.minY * inkScale), 0)..<min(Int(ceil(area.maxY * inkScale)), drawing.high)
        guard !columns.isEmpty, !rows.isEmpty else { fail("nothing to look at in \(area)") }
        var found = ground, distance: CGFloat = 0
        for x in columns {
            for y in rows {
                let parts = drawing.parts(x, y), away = zip(parts, ground).map { abs($0 - $1) }.reduce(0, +)
                if away > distance { (found, distance) = (parts, away) }
            }
        }
        return told(found)
    }

    static func sRGB(_ color: NSColor) -> [CGFloat] {
        guard let color = color.usingColorSpace(.sRGB) else { fail("no colour \(color)") }
        return [color.redComponent, color.greenComponent, color.blueComponent]
    }

    static func ghostInk(_ look: NSAppearance, ground: NSColor) {
        let view = GhostView(frame: .zero)
        view.text = "next Tuesday at nine"
        view.font = .systemFont(ofSize: 20)
        view.baseline = 10
        view.frame = NSRect(x: 0, y: 0, width: view.fittingSize.width + 4, height: view.fittingSize.height + 14)
        let picture = drawn(view.bounds.size, on: ground, in: look) { view.draw(view.bounds) }, page = sRGB(ground)
        let width = (view.text as NSString).size(withAttributes: [.font: view.font]).width, height = view.font.capHeight
        let cap = NSRect(x: width + 6, y: view.baseline + height / 2 - 2, width: view.chrome - 8, height: 4)
        say("text", farthest(from: page, in: NSRect(x: 0, y: view.baseline, width: width, height: height), of: picture))
        say("tab", farthest(from: page, in: cap.insetBy(dx: 3, dy: 0), of: picture))
        say("cap", farthest(from: page, in: NSRect(x: cap.minX, y: cap.minY, width: 1.5, height: cap.height), of: picture))
        say("page", told(picture.parts(1, picture.high - 2)))
    }

    static func offerInk(first: NSAppearance, then: NSAppearance) {
        let label = OfferLabel(text: "Accept the meeting on Thursday at half past nine", lineHeight: 20)
        var size = NSSize.zero
        first.performAsCurrentDrawingAppearance { size = NSSize(width: label.size.width, height: label.size.height + 4) }
        let bounds = NSRect(origin: .zero, size: size)
        _ = drawn(size, on: .windowBackgroundColor, in: first) { label.draw(in: bounds) }
        let picture = drawn(size, on: .windowBackgroundColor, in: then) { label.draw(in: bounds) }
        let chip = picture.parts(Int(14 * inkScale), picture.high / 2)
        say("ground", told(chip))
        say("text", farthest(from: chip, in: NSRect(x: size.width * 0.4, y: size.height / 2 - 3, width: size.width * 0.2, height: 6), of: picture))
        say("tab", farthest(from: chip, in: NSRect(x: size.width - 29, y: size.height / 2 - 2, width: 17, height: 4), of: picture))
    }
}
"""#
}
