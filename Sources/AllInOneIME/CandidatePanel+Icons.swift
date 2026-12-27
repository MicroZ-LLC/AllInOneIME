import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension CandidateView {
    static func draw(_ icon: Icon, in frame: NSRect, dark: Bool = false, chosen: Bool = false) {
        let picture = icon.picture
        if let picture, icon.isWholePicture { return draw(picture, fitting: frame) }
        let look = IconLook.inPanel(icon.token, dark: dark, chosen: chosen, seesThrough: seesThrough, strong: increasesContrast)
        look.drawTile(in: frame)
        if let picture { return draw(picture, fitting: inner(frame, IconLook.pictureShare)) }
        if let emoji = icon.emoji { return draw(emoji: emoji, in: frame) }
        drawSymbol(icon.symbol, ink: NSColor(look.ink), in: frame, dark: dark && !chosen)
    }

    private static func inner(_ frame: NSRect, _ share: Double) -> NSRect {
        frame.insetBy(dx: frame.width * (1 - share) / 2, dy: frame.height * (1 - share) / 2)
    }

    private static func draw(_ image: NSImage, fitting frame: NSRect) {
        let size = image.size
        let scale = size.width > 0 && size.height > 0 ? min(frame.width / size.width, frame.height / size.height) : 1
        let fitted = NSSize(width: size.width * scale, height: size.height * scale)
        let rect = NSRect(x: frame.midX - fitted.width / 2, y: frame.midY - fitted.height / 2, width: fitted.width, height: fitted.height)
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    private static func draw(emoji: String, in frame: NSRect) {
        let font = NSFont.systemFont(ofSize: frame.height * IconLook.emojiShare)
        let text = NSAttributedString(string: emoji, attributes: [.font: font, .foregroundColor: NSColor.labelColor])
        let size = text.size()
        text.draw(at: NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
    }

    private static func drawSymbol(_ name: String, ink: NSColor, in frame: NSRect, dark: Bool) {
        let points = frame.height * IconLook.symbolShare
        guard let image = symbol(IconLook.lineSymbol(name), pointSize: points, color: ink, dark: dark, cutOut: true, weight: .medium)
                ?? symbol("command", pointSize: points, color: ink, dark: dark, cutOut: true, weight: .medium) else { return }
        let size = image.size
        image.draw(in: NSRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height),
                   from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

private extension CandidateView.Icon {
    @MainActor var picture: NSImage? {
        if let item { return CandidateView.itemIcon(item) }
        return image.flatMap(CommandIcons.image)
    }

    var isWholePicture: Bool { item != nil || symbol == IconToken.Builtin.image.appleSymbol }
}
