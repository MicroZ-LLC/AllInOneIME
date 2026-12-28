import AllInOneIMECore
import AppKit

public struct IconLook: Equatable, Sendable {
    public typealias RGB = MagicKeyPalette.RGB

    public struct Layer: Equatable, Sendable {
        public let color: RGB
        public let alpha: Double
    }

    public let ground: Layer
    public let edge: Layer
    public let ink: RGB

    public static let cornerShare = 0.23
    public static let symbolShare = 0.5
    public static let pictureShare = 0.68
    public static let emojiShare = 0.6
    public static let edgeWidth = 0.75
    static let contrast = 3.0
    static let glow = RGB(hex: 0xE4E1FF)
    static let glowShare = 0.22
    static let restingLightPanel = 0.98

    public init(_ color: IconToken.Color, dark: Bool, on backgrounds: [RGB], strong: Bool = false) {
        self.init(color, dark: dark, ground: Self.glass(dark: dark), on: backgrounds, strong: strong)
    }

    public static func inSettings(_ color: IconToken.Color, dark: Bool, strong: Bool) -> IconLook {
        let backgrounds = PanelGround.behindText(dark: dark, seesThrough: true)
        guard !dark else { return IconLook(color, dark: true, on: backgrounds, strong: strong) }
        let black = PanelGround.gray(0)
        return IconLook(color, dark: false, ground: Layer(color: black, alpha: 0.05), edge: Layer(color: black, alpha: strong ? 0.8 : 0.12),
                        on: backgrounds, strong: strong)
    }

    private init(_ color: IconToken.Color, dark: Bool, ground: Layer, edge: Layer? = nil, on backgrounds: [RGB], strong: Bool) {
        let own = RGB(color.tone(dark: dark).ink), lit = dark ? PanelGround.layer(Self.glow, Self.glowShare, over: [own]) : [own]
        self.ground = ground
        self.edge = edge ?? Layer(color: RGB(hex: dark ? 0xC4BEFF : 0x6E60DC), alpha: strong ? 0.8 : dark ? 0.27 : 0.24)
        ink = MagicKeyPalette.legible(lit.first ?? own, on: PanelGround.layer(ground.color, ground.alpha, over: backgrounds),
                                      minimum: Self.contrast, dark: dark)
    }

    private static func glass(dark: Bool) -> Layer { Layer(color: RGB(hex: dark ? 0xBEB7FF : 0x6E60DC), alpha: dark ? 0.13 : 0.09) }

    static func restingLightTile(seesThrough: Bool) -> Layer {
        let glass = glass(dark: false), panel = seesThrough ? PanelGround.gray(restingLightPanel) : PanelGround.solid(dark: false)
        return PanelGround.layer(glass.color, glass.alpha, over: [panel]).first.map { Layer(color: $0, alpha: 1) } ?? glass
    }

    private static func rows(dark: Bool, seesThrough: Bool) -> [RGB] {
        let plain = PanelGround.behindText(dark: dark, seesThrough: seesThrough)
        return plain + PanelGround.layer(PanelGround.gray(dark ? 1 : 0), dark ? PanelLight.hover.dark : PanelLight.hover.light, over: plain)
    }

    public static func inPanel(_ color: IconToken.Color, dark: Bool, chosen: Bool, seesThrough: Bool, strong: Bool) -> IconLook {
        guard chosen else { return IconLook(color, dark: dark, on: rows(dark: dark, seesThrough: seesThrough), strong: strong) }
        let tile = dark ? glass(dark: false) : restingLightTile(seesThrough: seesThrough)
        return IconLook(color, dark: false, ground: tile, on: [PanelLight.chosenFill(dark: dark, strong: strong)], strong: strong)
    }
}

extension IconLook {
    public func drawTile(in frame: CGRect) {
        let width = Self.edgeWidth, radius = frame.width * Self.cornerShare
        ground.nsColor.setFill()
        NSBezierPath(roundedRect: frame, xRadius: radius, yRadius: radius).fill()
        let line = NSBezierPath(roundedRect: frame.insetBy(dx: width / 2, dy: width / 2), xRadius: radius - width / 2, yRadius: radius - width / 2)
        line.lineWidth = width
        edge.nsColor.setStroke()
        line.stroke()
    }

    public static func lineSymbol(_ name: String) -> String {
        guard name.hasSuffix(".fill") else { return name }
        let line = String(name.dropLast(".fill".count))
        return NSImage(systemSymbolName: line, accessibilityDescription: nil) == nil ? name : line
    }
}

extension IconLook.Layer {
    public var nsColor: NSColor { NSColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: alpha) }
}

extension MagicKeyPalette.RGB {
    init(_ color: IconTone.RGB) {
        self.init(red: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255)
    }
}
