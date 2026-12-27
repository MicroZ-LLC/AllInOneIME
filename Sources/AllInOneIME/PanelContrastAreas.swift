import AllInOneIMECore
import AllInOneIMEMac
import AppKit

struct PanelContrastArea {
    var name: String
    var frame: NSRect
}

struct PanelPixels {
    private let bytes: [UInt8]
    private let width: Int
    private let height: Int

    init?(_ shown: CGImage, on screen: CGColorSpace) {
        guard let image = shown.copy(colorSpace: screen), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        (width, height) = (image.width, image.height)
        var drawn = [UInt8](repeating: 0, count: width * height * 4)
        let made = drawn.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                    bytesPerRow: image.width * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        guard made else { return nil }
        bytes = drawn
    }

    func contrast(in frame: NSRect, scale: CGFloat) -> Double? {
        let left = max(Int(frame.minX * scale), 0), right = min(Int(frame.maxX * scale), width) - 1
        let top = max(Int(frame.minY * scale), 0), bottom = min(Int(frame.maxY * scale), height) - 1
        guard left < right, top < bottom else { return nil }
        let edge = (left...right).map { color($0, top) } + (top...bottom).flatMap { [color(left, $0), color(right, $0)] }
        let inside = Set((top...bottom).flatMap { y in (left...right).map { key($0, y) } }).map(Self.color)
        let behind = Self.average(edge)
        guard let ink = inside.max(by: { MagicKeyPalette.contrast($0, behind) < MagicKeyPalette.contrast($1, behind) }) else { return nil }
        let ratios = edge.map { MagicKeyPalette.contrast(ink, $0) }.sorted()
        return ratios[ratios.count / 4]
    }

    private func key(_ x: Int, _ y: Int) -> Int {
        let start = (y * width + x) * 4
        return Int(bytes[start]) << 16 | Int(bytes[start + 1]) << 8 | Int(bytes[start + 2])
    }

    private func color(_ x: Int, _ y: Int) -> MagicKeyPalette.RGB { Self.color(key(x, y)) }

    private static func color(_ key: Int) -> MagicKeyPalette.RGB {
        MagicKeyPalette.RGB(red: Double(key >> 16) / 255, green: Double(key >> 8 & 0xFF) / 255, blue: Double(key & 0xFF) / 255)
    }

    private static func average(_ colors: [MagicKeyPalette.RGB]) -> MagicKeyPalette.RGB {
        let count = Double(colors.count)
        return MagicKeyPalette.RGB(
            red: colors.map(\.red).reduce(0, +) / count, green: colors.map(\.green).reduce(0, +) / count,
            blue: colors.map(\.blue).reduce(0, +) / count)
    }
}

extension CandidateView {
    var contrastAreas: [PanelContrastArea] {
        rowLayouts.indices.filter { !rowLayouts[$0].frame.isEmpty }.flatMap(rowContrastAreas) + headerContrastAreas + footerContrastAreas
    }

    private func rowContrastAreas(_ index: Int) -> [PanelContrastArea] {
        guard let parts = magnifiedParts(index) else { return [] }
        let row = model.rows[index], state = index == model.highlighted ? "chosen " : index == hovered ? "hovered " : ""
        var areas: [PanelContrastArea] = []
        func add(_ name: String, _ frame: NSRect?) {
            if let frame { areas.append(PanelContrastArea(name: state + name, frame: frame)) }
        }
        if !row.label.isEmpty { add("number", parts.keycap?.insetBy(dx: 3, dy: 3)) }
        add("comment", parts.description?.insetBy(dx: -1, dy: 0))
        if row.tag != nil { add("tag", parts.action?.insetBy(dx: 5, dy: 2)) }
        if index == model.highlighted, row.tag == nil, row.action != nil, let action = parts.action {
            let key = parts.scale * Self.smallKeycapWidth("⏎")
            add("action", NSRect(x: action.minX - 2, y: action.minY, width: action.width - key - 2, height: action.height))
            add("action key", NSRect(x: action.maxX - key, y: action.minY, width: key, height: action.height).insetBy(dx: 3, dy: 3))
        }
        if row.kind == .original { add("original", parts.primary) }
        for marked in row.marks?.warned ?? [] { add("warning", contrastFrame(of: marked, in: row, parts)) }
        for marked in row.marks?.changed ?? [] { add("changed word", contrastFrame(of: marked, in: row, parts)) }
        return areas
    }

    private func contrastFrame(of marked: Range<Int>, in row: PanelModel.Row, _ parts: MagnifiedParts) -> NSRect {
        let selected = parts.scale > 1.1
        let drawn = NSMutableAttributedString(string: row.text, attributes: [.font: Fonts.text(for: row.kind, selected: selected)])
        colorChanges(drawn, of: row.text, marks: row.marks, selected: selected)
        func width(_ characters: Int) -> CGFloat {
            let units = String(row.text.prefix(characters)).utf16.count
            return drawn.attributedSubstring(from: NSRange(location: 0, length: units)).size().width
        }
        let before = width(marked.lowerBound)
        return NSRect(
            x: parts.primary.minX + parts.scale * before, y: parts.primary.minY,
            width: parts.scale * (width(marked.upperBound) - before), height: parts.primary.height)
    }

    private var headerContrastAreas: [PanelContrastArea] {
        guard let headerFrame, let header = headerString() else { return [] }
        let width = min(ceil(header.size().width), headerFrame.width)
        return [
            PanelContrastArea(
                name: "header", frame: NSRect(x: headerFrame.minX - 1, y: headerFrame.minY, width: width + 2, height: headerFrame.height))
        ]
    }

    private var footerContrastAreas: [PanelContrastArea] {
        guard showsFooter else { return [] }
        let inset = Metrics.padding + Metrics.rowInsetX, top = footerY + 1 + Metrics.footerGap, height = Metrics.smallKeycapHeight
        var areas: [PanelContrastArea] = []
        func add(_ name: String, x: CGFloat, width: CGFloat) {
            areas.append(PanelContrastArea(name: name, frame: NSRect(x: x, y: top, width: width, height: height)))
        }
        var right = settingsFrame.map { $0.minX - SettingsButtonMetrics.gap } ?? bounds.width - inset
        if let detail = model.detail, model.detailHint == nil {
            let width = ceil(Self.width(detail, Fonts.detail))
            add("detail", x: right - width - 1, width: width + 2)
            right -= width + 16
        }
        let hints = footerParts.hints
        var x = inset
        if let note = footerParts.note {
            add("note", x: x - 1, width: ceil(Self.width(note, Fonts.footer)) + 2)
            x = right - hints.map(Self.hintWidth).reduce(0, +) - CGFloat(max(hints.count - 1, 0)) * Metrics.hintGap
        }
        for hint in hints {
            let key = hint.key.isEmpty ? 0 : Self.smallKeycapWidth(hint.key)
            if key > 0 {
                areas.append(
                    PanelContrastArea(name: "keycap", frame: NSRect(x: x, y: top, width: key, height: height).insetBy(dx: 3, dy: 2)))
            }
            add("hint", x: x + key + 4, width: Self.hintWidth(hint) - key - 3)
            x += Self.hintWidth(hint) + Metrics.hintGap
        }
        return areas
    }
}
