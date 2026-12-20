import AllInOneIMECore
import AppKit

public enum WeekStatsShareImage {
    public enum Appearance: Sendable {
        case light, dark

        @MainActor public static var current: Appearance {
            NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light
        }

        var name: NSAppearance.Name { self == .dark ? .darkAqua : .aqua }
    }

    public enum Failure: Error {
        case drawing
        case pasteboard
    }

    public static func render(week: WeekStats.Snapshot, language: String, hideOwnCommandNames: Bool, appearance: Appearance,
                              icon: @escaping (WeekStats.Snapshot.CommandCount) -> IconToken = WeekStatsCard.builtInIcon) throws -> Data {
        let card = WeekStatsCard(week: week, language: language, style: .share, hideOwnCommandNames: hideOwnCommandNames, icon: icon)
        let size = WeekStatsCard.shareSize
        let scale: CGFloat = 2
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let cg = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
                                 bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw Failure.drawing }
        cg.translateBy(x: 0, y: size.height * scale)
        cg.scaleBy(x: scale, y: -scale)
        let flipped = NSGraphicsContext(cgContext: cg, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = flipped
        (NSAppearance(named: appearance.name) ?? NSAppearance.currentDrawing()).performAsCurrentDrawingAppearance {
            card.draw(in: CGRect(origin: .zero, size: size))
        }
        flipped.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        guard let image = cg.makeImage() else { throw Failure.drawing }
        let rep = NSBitmapImageRep(cgImage: image)
        rep.size = size
        guard let png = rep.representation(using: .png, properties: [:]) else { throw Failure.drawing }
        return png
    }

    public static func copy(week: WeekStats.Snapshot, language: String, hideOwnCommandNames: Bool, appearance: Appearance,
                            icon: @escaping (WeekStats.Snapshot.CommandCount) -> IconToken = WeekStatsCard.builtInIcon,
                            to pasteboard: NSPasteboard = .general) throws {
        let png = try render(week: week, language: language, hideOwnCommandNames: hideOwnCommandNames, appearance: appearance,
                             icon: icon)
        guard put(png, on: pasteboard) else { throw Failure.pasteboard }
    }

    @discardableResult
    public static func put(_ png: Data, on pasteboard: NSPasteboard = .general) -> Bool {
        pasteboard.clearContents()
        pasteboard.declareTypes([.png, .tiff], owner: nil)
        guard pasteboard.setData(png, forType: .png) else { return false }
        if let tiff = NSBitmapImageRep(data: png)?.tiffRepresentation { pasteboard.setData(tiff, forType: .tiff) }
        return true
    }
}
