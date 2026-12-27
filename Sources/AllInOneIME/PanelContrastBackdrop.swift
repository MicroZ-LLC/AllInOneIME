import AppKit

final class PanelContrastBackdrop: NSView {
    enum Scene: String, CaseIterable { case white, black, colour, code, photo }

    private static let colourStops = [0xD2603C, 0xDC973C, 0xEACF4B, 0xA2C552, 0x81C066, 0x6A9CB4, 0x638CDC]
    private let scene: Scene

    init(scene: Scene) {
        self.scene = scene
        super.init(frame: NSRect(origin: .zero, size: PanelShowcase.backdrop.size))
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        switch scene {
        case .white: fill(.white)
        case .black: fill(.black)
        case .colour: NSGradient(colors: Self.colourStops.map(Self.color))?.draw(in: bounds, angle: 0)
        case .code: drawCode()
        case .photo: drawPhoto()
        }
    }

    private static func color(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    private func fill(_ color: NSColor) {
        color.setFill()
        bounds.fill()
    }

    private func drawCode() {
        fill(NSColor(white: 0.12, alpha: 1))
        let colors: [NSColor] = [.systemPink, .systemGreen, .systemYellow, .systemTeal, .white]
        for line in 0..<30 {
            let code = "    let value\(line) = makeSomething(named: \"sample\", count: \(line * 7)) // \(line)"
            code.draw(
                at: NSPoint(x: 8, y: CGFloat(line) * 15),
                withAttributes: [
                    .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
                    .foregroundColor: colors[line % colors.count],
                ])
        }
    }

    private func drawPhoto() {
        NSGradient(colors: [.black, .systemBlue, .systemOrange, .white])?.draw(in: bounds, angle: 25)
        for index in 0..<4000 {
            let shade = CGFloat((index * 37) % 100) / 100
            NSColor(white: shade, alpha: 0.5).setFill()
            NSRect(
                x: CGFloat((index * 131) % Int(bounds.width)), y: CGFloat((index * 71) % Int(bounds.height)),
                width: 6, height: 6
            ).fill()
        }
    }
}
