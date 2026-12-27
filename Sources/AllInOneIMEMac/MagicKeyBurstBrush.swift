import CoreGraphics
import Foundation

@MainActor
struct MagicKeyBurstBrush {
    let palette: MagicKeyBurstPalette

    private static let ringLines: [(width: CGFloat, strength: Double)] = [(26, 0.05), (16, 0.08), (9, 0.16), (4.5, 0.34), (1.8, 1)]

    private static let glowLines: [(width: CGFloat, strength: Double)] = (0..<16).map { step in
        let way = Double(step) / 15
        return (CGFloat(1.5 + 44 * pow(1 - way, 1.7)), 0.025 + 0.075 * way * way)
    }

    static func ripple(around plate: CGRect, spread: CGFloat) -> CGPath {
        let height = 45 * (1 - exp(-spread / 45))
        return CGPath(ellipseIn: plate.insetBy(dx: -spread, dy: -height), transform: nil)
    }

    static func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
        let most = max(0, min(radius, min(rect.width, rect.height) / 2))
        return CGPath(roundedRect: rect, cornerWidth: most, cornerHeight: most, transform: nil)
    }

    func draw(_ ring: MagicKeyBurst.Ring, on outline: CGPath, strength: Double, in context: CGContext) {
        let strength = ring.strength * strength
        guard strength > 0.004,
              let colors = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: palette.ringColors(floor: ring.floor) as CFArray,
                                      locations: nil) else { return }
        let box = outline.boundingBoxOfPath
        for line in Self.ringLines {
            context.saveGState()
            if palette.dark { context.setBlendMode(.plusLighter) }
            context.setAlpha(min(1, strength * line.strength))
            context.addPath(outline)
            context.setLineWidth(line.width * ring.thickness)
            context.replacePathWithStrokedPath()
            context.clip()
            CGContextDrawConicGradient(context, colors, CGPoint(x: box.midX, y: box.midY), ring.turn * 2 * .pi)
            context.restoreGState()
        }
    }

    func drawRipple(_ ring: MagicKeyBurst.Ring, on outline: CGPath, strength: Double, within area: CGRect, in context: CGContext) {
        let strength = ring.strength * strength, box = outline.boundingBoxOfPath
        guard strength > 0.004,
              let colors = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: palette.ringColors(floor: ring.floor) as CFArray,
                                      locations: nil) else { return }
        context.saveGState()
        context.clip(to: area)
        if palette.dark { context.setBlendMode(.plusLighter) }
        context.beginTransparencyLayer(in: area, auxiliaryInfo: nil)
        if palette.dark { context.setBlendMode(.plusLighter) }
        for line in Self.glowLines {
            context.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: min(1, strength * line.strength)))
            context.setLineWidth(line.width * ring.thickness)
            context.addPath(outline)
            context.strokePath()
        }
        context.setBlendMode(.sourceIn)
        CGContextDrawConicGradient(context, colors, CGPoint(x: box.midX, y: box.midY), ring.turn * 2 * .pi)
        context.endTransparencyLayer()
        context.restoreGState()
    }

    func drawStreaks(_ streaks: [MagicKeyBurst.Streak], strength: Double, in context: CGContext) {
        guard !streaks.isEmpty else { return }
        context.saveGState()
        if palette.dark { context.setBlendMode(.plusLighter) }
        context.setAlpha(strength)
        context.setLineCap(.round)
        for streak in streaks {
            context.setStrokeColor(palette.color(of: streak))
            context.setLineWidth(streak.width)
            context.move(to: streak.from)
            context.addLine(to: CGPoint(x: streak.to.x + 0.01, y: streak.to.y))
            context.strokePath()
        }
        context.restoreGState()
    }

    func drawBeam(_ beam: MagicKeyBurst.Beam, from start: CGPoint, length: CGFloat, strength: Double, within area: CGRect, in context: CGContext) {
        guard let picture = MagicKeyBeamPicture.of(dark: palette.dark),
              let reveal = Self.fade([(1, 0), (1, beam.run * 0.72), (beam.run < 1 ? 0 : 1, min(beam.run + 0.001, 1))]) else { return }
        let ending = CGPoint(x: start.x + length, y: start.y)
        context.saveGState()
        context.clip(to: area)
        context.setAlpha(min(1, beam.strength * strength * (palette.dark ? 0.42 : 0.32)))
        context.beginTransparencyLayer(in: area, auxiliaryInfo: nil)
        context.draw(picture, in: CGRect(x: start.x, y: start.y - 78, width: length, height: 156))
        context.setBlendMode(.destinationIn)
        context.drawLinearGradient(reveal, start: start, end: ending, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.endTransparencyLayer()
        context.restoreGState()
        drawTip(at: CGPoint(x: start.x + length * beam.run * 0.9, y: start.y), strength: beam.strength * strength * (1 - beam.run) * 0.7, in: context)
    }

    private func drawTip(at point: CGPoint, strength: Double, in context: CGContext) {
        let near = palette.beamTip, colors = [near.cgColor(min(1, strength)), palette.aura.cgColor(0)] as CFArray
        guard strength > 0.01, let glow = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: nil) else { return }
        context.saveGState()
        if palette.dark { context.setBlendMode(.plusLighter) }
        context.drawRadialGradient(glow, startCenter: point, startRadius: 0, endCenter: point, endRadius: 46, options: [])
        context.restoreGState()
    }

    private static func fade(_ stops: [(alpha: CGFloat, place: Double)]) -> CGGradient? {
        CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: $0.alpha) } as CFArray,
                   locations: stops.map { CGFloat($0.place) })
    }
}

@MainActor
enum MagicKeyBeamPicture {
    private static var made: [Bool: CGImage] = [:]

    static func of(dark: Bool) -> CGImage? {
        if made[dark] == nil { made[dark] = PanelLightPictures.wideBeam(near: MagicKeyPalette.RGB(hex: dark ? 0xF2EFFF : 0x8072EE), far: MagicKeyPalette.RGB(hex: dark ? 0x827AE4 : 0x8072EE)) }
        return made[dark]
    }
}
