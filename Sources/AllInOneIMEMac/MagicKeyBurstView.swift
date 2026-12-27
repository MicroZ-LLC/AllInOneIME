import AppKit
import QuartzCore

public final class MagicKeyBurstView: NSView {
    private struct Run {
        var burst: MagicKeyBurst
        var startedAt: Double
        var replacedAt: Double?
    }

    public static let room: CGFloat = 110

    private var runs: [Run] = []
    private var time = 0.0
    private var link: CADisplayLink?
    private let palette: MagicKeyBurstPalette
    private weak var anchor: NSView?
    private let changed: @MainActor ([CGFloat]?) -> Void

    private static let leaving = 0.16
    private static let ringLines: [(width: CGFloat, strength: Double)] = [(26, 0.05), (16, 0.08), (9, 0.16), (4.5, 0.34), (1.8, 1)]

    public init(over anchor: NSView, dark: Bool, changed: @escaping @MainActor ([CGFloat]?) -> Void) {
        palette = MagicKeyBurstPalette(dark: dark)
        (self.anchor, self.changed) = (anchor, changed)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.zPosition = 1
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override public var isFlipped: Bool { true }
    override public func hitTest(_ point: NSPoint) -> NSView? { nil }

    public func play(_ burst: MagicKeyBurst) {
        guard let content = anchor?.window?.contentView else { return stop() }
        let now = CACurrentMediaTime()
        for index in runs.indices where runs[index].replacedAt == nil { runs[index].replacedAt = now }
        runs.append(Run(burst: burst, startedAt: now))
        if superview !== content { content.addSubview(self) }
        if link == nil {
            let link = displayLink(target: self, selector: #selector(step))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            self.link = link
        }
        show(at: now)
    }

    public func stop() {
        link?.invalidate()
        link = nil
        runs = []
        removeFromSuperview()
        changed(nil)
    }

    @objc private func step(_ link: CADisplayLink) { show(at: link.targetTimestamp) }

    private func show(at now: Double) {
        time = now
        runs.removeAll { run in
            now - run.startedAt >= run.burst.duration || run.replacedAt.map { now - $0 >= Self.leaving } ?? false
        }
        guard let current = runs.last, current.replacedAt == nil, let anchor, let content = superview, anchor.window === window else { return stop() }
        frame = anchor.convert(anchor.bounds, to: content).insetBy(dx: -Self.room, dy: -Self.room)
        let played = max(0, now - current.startedAt)
        changed(current.burst.new.indices.map { current.burst.drop($0, at: played) })
        needsDisplay = true
    }

    override public func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.translateBy(x: Self.room, y: Self.room)
        for run in runs {
            let strength = run.replacedAt.map { 1 - min(max((time - $0) / Self.leaving, 0), 1) } ?? 1
            draw(run.burst, at: max(0, time - run.startedAt), strength: strength, legends: run.replacedAt == nil, in: context)
        }
    }

    func draw(_ burst: MagicKeyBurst, at played: Double, strength: Double, legends: Bool, in context: CGContext) {
        let plate = burst.plate
        context.saveGState()
        context.addRect(plate.insetBy(dx: -Self.room, dy: -Self.room))
        context.addPath(Self.rounded(plate.insetBy(dx: 1, dy: 1), MagicKeyLayout.plateRadius))
        context.clip(using: .evenOdd)
        drawAura(burst.aura(at: played) * strength, around: plate, in: context)
        for ring in burst.plateRings(at: played) {
            let around = plate.insetBy(dx: -ring.spread, dy: -ring.spread)
            draw(ring, on: Self.rounded(around, MagicKeyLayout.plateRadius + ring.spread), floor: 0.45, thickness: 1, strength: strength, in: context)
        }
        context.restoreGState()
        if legends { drawLegends(burst, at: played, in: context) }
        for (index, key) in burst.new.enumerated() {
            let cap = Self.rounded(key.cap.insetBy(dx: -1, dy: -1), key.cap.height * 0.1 + 1)
            draw(burst.capRing(index, at: played), on: cap, floor: 0.4, thickness: 0.7, strength: strength, in: context)
        }
        drawStreaks(burst.streaks(at: played), strength: strength, in: context)
    }

    private static func rounded(_ rect: CGRect, _ radius: CGFloat) -> CGPath {
        let most = max(0, min(radius, min(rect.width, rect.height) / 2))
        return CGPath(roundedRect: rect, cornerWidth: most, cornerHeight: most, transform: nil)
    }

    private func drawAura(_ strength: Double, around plate: CGRect, in context: CGContext) {
        guard strength > 0.004, plate.height > 0 else { return }
        let colors = [palette.aura.cgColor(strength), palette.aura.cgColor(0)] as CFArray
        guard let fade = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: nil) else { return }
        context.saveGState()
        context.translateBy(x: plate.midX, y: plate.midY)
        context.scaleBy(x: (plate.width + 100) / (plate.height + 100), y: 1)
        context.drawRadialGradient(fade, startCenter: .zero, startRadius: 20, endCenter: .zero, endRadius: 88, options: [])
        context.restoreGState()
    }

    private func draw(_ ring: MagicKeyBurst.Ring, on outline: CGPath, floor: Double, thickness: CGFloat, strength: Double, in context: CGContext) {
        let strength = ring.strength * strength
        guard strength > 0.004,
              let colors = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: palette.ringColors(floor: floor) as CFArray,
                                      locations: nil) else { return }
        let box = outline.boundingBoxOfPath
        for line in Self.ringLines {
            context.saveGState()
            if palette.dark { context.setBlendMode(.plusLighter) }
            context.setAlpha(min(1, strength * line.strength))
            context.addPath(outline)
            context.setLineWidth(line.width * thickness)
            context.replacePathWithStrokedPath()
            context.clip()
            CGContextDrawConicGradient(context, colors, CGPoint(x: box.midX, y: box.midY), ring.turn * 2 * .pi)
            context.restoreGState()
        }
    }

    private func drawLegends(_ burst: MagicKeyBurst, at played: Double, in context: CGContext) {
        for (index, key) in burst.old.enumerated() { draw(key, burst.oldLegend(index, at: played), in: context) }
        for (index, key) in burst.new.enumerated() { draw(key, burst.newLegend(index, at: played), in: context) }
    }

    private func draw(_ key: MagicKeyBurst.Key, _ glimpse: MagicKeyBurst.Glimpse, in context: CGContext) {
        guard glimpse.opacity > 0.004 else { return }
        context.saveGState()
        context.setAlpha(glimpse.opacity)
        context.translateBy(x: key.cap.midX, y: key.cap.midY + glimpse.drop)
        if glimpse.heat > 0.01 { context.setShadow(offset: .zero, blur: 11, color: palette.halo.cgColor(glimpse.heat)) }
        context.setFillColor(palette.ink(heat: glimpse.heat).cgColor())
        context.addPath(key.legend)
        context.fillPath()
        context.restoreGState()
    }

    private func drawStreaks(_ streaks: [MagicKeyBurst.Streak], strength: Double, in context: CGContext) {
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
}
