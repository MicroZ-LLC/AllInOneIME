enum MagicKeyCardPlacesHarness {
    static let swift = #"""

extension OnlyOneChild {
    @MainActor
    struct Drawing {
        let bytes: [UInt8]
        let wide: Int
        let high: Int
        let height: CGFloat
        let step: CGFloat

        init?(_ window: NSWindow) {
            guard let size = window.contentView?.bounds.size, let image = bitmap(window)?.cgImage, let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            guard let data = context.data else { return nil }
            bytes = Array(UnsafeRawBufferPointer(start: data, count: image.width * image.height * 4))
            (wide, high) = (image.width, image.height)
            height = size.height
            step = size.width / CGFloat(image.width)
        }

        func pixel(_ column: Int, _ row: Int) -> ArraySlice<UInt8> { bytes[((row * wide + column) * 4)...].prefix(3) }

        func faceStart(in area: NSRect) -> CGFloat? {
            let palest = MagicKeyPalette.keyFaces(dark: false).flatMap { [$0.red, $0.green, $0.blue] }.min() ?? 1
            let row = Int((height - area.midY) / step), least = Int(palest * 255) - 4
            let columns = max(0, Int(area.minX / step))..<min(wide, Int(area.maxX / step)), block = pixel(columns.lowerBound, row)
            func isPale(_ column: Int) -> Bool { pixel(column, row).allSatisfy { Int($0) >= least } }
            func isDarkerThanTheBlock(_ column: Int) -> Bool { zip(pixel(column, row), block).allSatisfy { Int($1) - Int($0) > 16 } }
            guard let edge = columns.first(where: isDarkerThanTheBlock), let face = (edge..<columns.upperBound).first(where: isPale),
                  CGFloat(face - edge) * step <= 3 else { return nil }
            let inside = face..<(face + Int(4 / step))
            guard inside.upperBound <= columns.upperBound, inside.allSatisfy(isPale) else { return nil }
            return CGFloat(face) * step
        }

        func lines(in area: NSRect, over contrast: Int) -> [NSRect] {
            let columns = max(0, Int(area.minX / step))..<min(wide, Int(area.maxX / step))
            let rows = max(0, Int((height - area.maxY) / step))..<min(high, Int((height - area.minY) / step))
            let paper = pixel(columns.lowerBound, (rows.lowerBound + rows.upperBound) / 2)
            var lines: [NSRect] = []
            var inkedRow: Int?
            for row in rows {
                let inked = columns.filter { zip(pixel($0, row), paper).contains { abs(Int($0) - Int($1)) > contrast } }
                guard let first = inked.first, let last = inked.last else { continue }
                let ink = NSRect(x: CGFloat(first) * step, y: height - CGFloat(row + 1) * step, width: CGFloat(last + 1 - first) * step, height: step)
                let goesOn = inkedRow.map { CGFloat(row - $0 - 1) * step < 2 } ?? false
                if goesOn { lines[lines.count - 1] = lines[lines.count - 1].union(ink) } else { lines.append(ink) }
                inkedRow = row
            }
            return lines
        }
    }

    static func places(_ home: URL) throws {
        MagicChordStatus.shared.frozen = true
        let states: [(String, KeyShortcut?, [MagicChordTaker])] = [
            ("character", nil, []), ("optionF5", optionF5, []), ("optionSpace", MagicChord.recommended, []), ("taken", MagicChord.recommended, [spotlight]),
        ]
        for language in ["en", "zh"] {
            for (state, chord, takers) in states {
                for width in [620, 720] as [CGFloat] {
                    let model = try rig(home, character: "~", chord: chord).model
                    UIText.choice = language
                    MagicChordStatus.shared.check = takers.isEmpty ? nil : .taken(takers)
                    let sentence = takers.isEmpty ? nil
                        : MagicKeyText.cardTakenOff(chord: MagicChord.recommended, takers: takers, language: UIText.language)
                    place("\(language).\(state).\(Int(width))", model, sentence, width: width)
                }
            }
        }
        UIText.choice = "en"
    }

    static func place(_ name: String, _ model: SettingsModel, _ sentence: String?, width: CGFloat) {
        let page = VStack(spacing: 12) {
            MagicKeyCard(model: model)
            Color.black.frame(height: 4).accessibilityElement().accessibilityLabel("row")
            Spacer()
        }.padding(24).background(Color.white)
        let window = host(page, size: NSSize(width: width, height: 300))
        defer { window.close() }
        let all = window.contentView.map { nodes($0) } ?? []
        let spoken = sentence.map { ChordInlineText.spoken($0, language: UIText.language) }
        let parts: [(String, NSObject?)] = [
            ("key", field(window)), ("change", all.first { words($0).contains(tr("更换", "Change")) }), ("row", all.first { words($0).contains("row") }),
            ("words", spoken.flatMap { said in all.last { words($0).contains { $0.contains(said) } } }),
        ]
        var found: [String: NSRect] = [:]
        for (part, node) in parts {
            guard let place = node.flatMap({ frame($0, in: window) }) else { continue }
            found[part] = place
            emit("\(name).\(part)", NSStringFromRect(place))
        }
        guard let key = found["key"], let row = found["row"], let change = found["change"], let drawing = Drawing(window) else { return }
        let drawn = drawing.faceStart(in: NSRect(x: row.minX + 4, y: key.midY, width: 72, height: 1))
        let beside = NSRect(x: key.maxX + 4, y: key.minY - 12, width: change.maxX - key.maxX, height: key.height + 24)
        let blockEnd = row.maxY + 12
        let under = NSRect(x: row.minX + 8, y: blockEnd + 4, width: row.width - 16, height: key.minY - blockEnd - 8)
        func told(_ area: NSRect) -> String {
            let lines = drawing.lines(in: area, over: 60)
            return lines.isEmpty ? "none" : lines.map(NSStringFromRect).joined(separator: "|")
        }
        emit("\(name).block", "\(drawing.height - 24 - blockEnd)")
        emit("\(name).drawn", drawn.map { "\($0)" } ?? "no edge of a key with its face behind it")
        emit("\(name).lines", told(beside))
        emit("\(name).below", told(under))
        if let sentence { emit("\(name).needs", "\(ChordInlineText.width(sentence, fontSize: MagicKeyCard.calloutSize))") }
    }
}
"""#
}
