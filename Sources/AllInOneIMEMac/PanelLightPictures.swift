import CoreGraphics
import Foundation

struct PanelLightPictures: @unchecked Sendable {
    var beam: CGImage
    var specks: [CGImage]
    var mote: CGImage

    static let pixels = 2.0
    static let tile = CGSize(width: 340, height: PanelBeam.height)

    static func make(on ground: PanelLight.Ground) -> PanelLightPictures? {
        var random = LightRandom(seed: 80)
        guard let beam = beam(on: ground, random: &random),
              let fine = specks(7600, falloff: 3.2, on: ground, random: &random),
              let coarse = specks(2600, falloff: 2.4, on: ground, random: &random),
              let mote = mote(on: ground) else { return nil }
        return PanelLightPictures(beam: beam, specks: [fine, coarse], mote: mote)
    }

    private static func beam(on ground: PanelLight.Ground, random: inout LightRandom) -> CGImage? {
        let light = PanelBeam(), near = ground.near, far = ground.far
        let columns = Int((PanelBeam.lead + PanelBeam.length) * pixels), rows = Int(PanelBeam.height * pixels)
        return picture(columns, rows) { column, row in
            let x = Double(column) / pixels - PanelBeam.lead, y = Double(row) / pixels - PanelBeam.height / 2
            let smooth = light.brightness(x: x, y: y)
            let grained = smooth * Double.random(in: 0.83...1.17, using: &random)
            let start = ground == .page ? min(max((x + 12) / 26, 0), 1) : 1
            return (blend(near, far, min(max(x, 0) / 85, 1)), min(grained, 0.96) * ground.share * start * start)
        }
    }

    static func wideBeam(near: PanelLight.RGB, far: PanelLight.RGB) -> CGImage? {
        let grain = PanelBeam()
        return picture(Int(PanelBeam.length), Int(PanelBeam.height)) { column, row in
            let x = Double(column) + 0.5, y = Double(row) + 0.5 - PanelBeam.height / 2, along = x / PanelBeam.length
            let half = 20 + 44 * pow(along, 0.72)
            let inside = 1 / (1 + exp((abs(y) / half - 1) / ((0.24 + 0.5 * along.squareRoot()) * 0.32)))
            let streak = 0.72 + 0.3 * grain.noise(y / (half + 10) * 7 + 40, along * 2.2 + 5) + 0.3 * exp(-y * y / 160)
            let cloud = 0.76 + 0.48 * grain.noise(x / 31 + 9, y / 17 + 20)
            return (blend(near, far, along), min(inside * pow(1 - along, 1.1) * streak * cloud, 1))
        }
    }

    private static func specks(_ count: Int, falloff: Double, on ground: PanelLight.Ground, random: inout LightRandom) -> CGImage? {
        let columns = Int(tile.width * pixels), rows = Int(tile.height * pixels)
        var bright = [Double](repeating: 0, count: columns * rows)
        for _ in 0..<count {
            let at = Int.random(in: 0..<bright.count, using: &random)
            bright[at] = 0.08 + 0.85 * pow(Double.random(in: 0..<1, using: &random), falloff)
        }
        let color = ground.dust
        return picture(columns, rows) { (color, bright[$1 * columns + $0]) }
    }

    private static func mote(on ground: PanelLight.Ground) -> CGImage? {
        let side = 24, middle = Double(side) / 2, color = ground.dust
        return picture(side, side) { column, row in
            let away = hypot(Double(column) + 0.5 - middle, Double(row) + 0.5 - middle) / middle
            return (color, min(exp(-pow(away / 0.16, 2)) + 0.22 * exp(-pow(away / 0.4, 2)), 1) * (away < 1 ? 1 : 0))
        }
    }

    private static func blend(_ a: PanelLight.RGB, _ b: PanelLight.RGB, _ share: Double) -> PanelLight.RGB {
        PanelLight.RGB(red: a.red + (b.red - a.red) * share, green: a.green + (b.green - a.green) * share, blue: a.blue + (b.blue - a.blue) * share)
    }

    static func picture(_ columns: Int, _ rows: Int, _ color: (Int, Int) -> (PanelLight.RGB, Double)) -> CGImage? {
        var bytes = [UInt8](repeating: 0, count: columns * rows * 4)
        for row in 0..<rows {
            for column in 0..<columns {
                let (ink, alpha) = color(column, row), at = (row * columns + column) * 4
                bytes[at] = UInt8(ink.red * alpha * 255)
                bytes[at + 1] = UInt8(ink.green * alpha * 255)
                bytes[at + 2] = UInt8(ink.blue * alpha * 255)
                bytes[at + 3] = UInt8(alpha * 255)
            }
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let data = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: columns * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil,
                       shouldInterpolate: true, intent: .defaultIntent)
    }
}
