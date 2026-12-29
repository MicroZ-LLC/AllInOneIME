import AllInOneIMEMac
import AppKit
import SwiftUI

struct KeyboardLockDrawing: View, Animatable {
    var pressed: Double
    var opened: Double
    @Environment(\.colorScheme) private var scheme
    private static let rim: CGFloat = 2.5

    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(pressed, opened) }
        set { (pressed, opened) = (newValue.first, newValue.second) }
    }

    private typealias Picture = KeyboardLockPicture
    private var dark: Bool { scheme == .dark }
    private var metal: Color { color(PanelLight.caret(dark: dark)) }
    private var keyhole: Color { dark ? color(PanelLight.chosenKeycap) : .white }

    var body: some View {
        Canvas { context, _ in
            drawKeyboard(in: context)
            drawLock(in: context)
        }
        .frame(width: Picture.size.width, height: Picture.size.height)
    }

    private func color(_ rgb: PanelLight.RGB) -> Color { Color(nsColor: NSColor(rgb)) }

    private func drawKeyboard(in context: GraphicsContext) {
        let base = Path(roundedRect: Picture.keyboard, cornerRadius: 14, style: .continuous)
        context.fill(base, with: .color(.primary.opacity(dark ? 0.08 : 0.07)))
        context.stroke(base, with: .color(.primary.opacity(0.14)), lineWidth: 0.75)
        let faces = Gradient(colors: MagicKeyPalette.keyFaces(dark: dark).map(color))
        for key in Picture.keys {
            let cap = Path(roundedRect: key, cornerRadius: 4, style: .continuous)
            context.fill(cap.offsetBy(dx: 0, dy: 1), with: .color(.black.opacity(dark ? 0.55 : 0.22)))
            context.fill(cap, with: .linearGradient(faces, startPoint: key.origin, endPoint: CGPoint(x: key.minX, y: key.maxY)))
            let light = Picture.light(on: key, pressed: pressed, opened: opened)
            guard light > 0.01 else { continue }
            let lit = color(Picture.color(on: key, dark: dark))
            var glow = context
            glow.addFilter(.shadow(color: lit.opacity(0.8 * light), radius: 6))
            glow.fill(cap, with: .color(lit.opacity(0.85 * light)))
        }
    }

    private func drawLock(in context: GraphicsContext) {
        var lock = context
        lock.addFilter(.shadow(color: .black.opacity(dark ? 0.6 : 0.3), radius: 6, y: 2))
        lock.drawLayer { layer in
            if !dark { drawRim(in: layer) }
            layer.stroke(shackle, with: .color(metal), style: StrokeStyle(lineWidth: Picture.shackleWidth, lineCap: .round))
            layer.fill(Path(roundedRect: Picture.body, cornerRadius: 12, style: .continuous), with: .color(metal))
        }
        let middle = CGPoint(x: Picture.body.midX, y: Picture.body.midY - 3)
        context.fill(Path(ellipseIn: CGRect(x: middle.x - 5, y: middle.y - 5, width: 10, height: 10)), with: .color(keyhole))
        context.fill(Path(roundedRect: CGRect(x: middle.x - 2, y: middle.y, width: 4, height: 13), cornerRadius: 2), with: .color(keyhole))
    }

    private func drawRim(in context: GraphicsContext) {
        context.stroke(shackle, with: .color(.white), style: StrokeStyle(lineWidth: Picture.shackleWidth + 2 * Self.rim, lineCap: .round))
        context.fill(Path(roundedRect: Picture.body.insetBy(dx: -Self.rim, dy: -Self.rim), cornerRadius: 12 + Self.rim, style: .continuous),
                     with: .color(.white))
    }

    private var shackle: Path {
        let frame = Picture.shackle, radius = frame.width / 2
        var path = Path()
        path.move(to: CGPoint(x: frame.minX, y: frame.maxY))
        path.addLine(to: CGPoint(x: frame.minX, y: frame.minY + radius))
        path.addArc(center: CGPoint(x: frame.midX, y: frame.minY + radius), radius: radius, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: frame.maxX, y: frame.maxY + Picture.shackleLift(opened: 1)))
        let swing = CGAffineTransform(translationX: frame.maxX, y: -Picture.shackleLift(opened: opened))
            .scaledBy(x: Picture.shackleSwing(opened: opened), y: 1).translatedBy(x: -frame.maxX, y: 0)
        return path.applying(swing)
    }
}
