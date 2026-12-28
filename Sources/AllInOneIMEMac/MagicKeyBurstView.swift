import AppKit
import QuartzCore

struct MagicKeyBurstRun {
    var burst: MagicKeyBurst
    var startedAt: Double
    var replacedAt: Double?

    private static let leaving = 0.16

    func played(at time: Double) -> Double { max(0, time - startedAt) }

    func strength(at time: Double) -> Double { replacedAt.map { 1 - min(max((time - $0) / Self.leaving, 0), 1) } ?? 1 }

    func isOver(at time: Double) -> Bool { time - startedAt >= burst.duration || strength(at: time) <= 0 }
}

public final class MagicKeyStageView: NSView {
    override public init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override public var isFlipped: Bool { true }
    override public func hitTest(_ point: NSPoint) -> NSView? { nil }
}

public final class MagicKeyBurstView: NSView {
    public static let room: CGFloat = 110

    private var runs: [MagicKeyBurstRun] = []
    private var time = 0.0
    private var link: CADisplayLink?
    private let palette: MagicKeyBurstPalette
    private var brush: MagicKeyBurstBrush { MagicKeyBurstBrush(palette: palette) }
    private weak var anchor: NSView?
    private weak var stage: MagicKeyStageView?
    private weak var row: MagicKeyRowLight?
    private let changed: @MainActor (MagicKeyBurst.Moment?) -> Void

    public init(over anchor: NSView, on stage: MagicKeyStageView, row: MagicKeyRowLight, dark: Bool,
                changed: @escaping @MainActor (MagicKeyBurst.Moment?) -> Void) {
        palette = MagicKeyBurstPalette(dark: dark)
        (self.anchor, self.stage, self.row, self.changed) = (anchor, stage, row, changed)
        super.init(frame: .zero)
        wantsLayer = true
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override public var isFlipped: Bool { true }
    override public func hitTest(_ point: NSPoint) -> NSView? { nil }

    public func play(_ burst: MagicKeyBurst) {
        guard let stage, stage.window != nil, stage.window === anchor?.window else { return stop() }
        let now = CACurrentMediaTime()
        for index in runs.indices where runs[index].replacedAt == nil { runs[index].replacedAt = now }
        runs.append(MagicKeyBurstRun(burst: burst, startedAt: now))
        if superview !== stage { stage.addSubview(self) }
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
        row?.clear()
        removeFromSuperview()
        changed(nil)
    }

    @objc private func step(_ link: CADisplayLink) { show(at: link.targetTimestamp) }

    private func show(at now: Double) {
        time = now
        runs.removeAll { $0.isOver(at: now) }
        guard let current = runs.last, current.replacedAt == nil, let anchor, let stage = superview, anchor.window === window else { return stop() }
        frame = anchor.convert(anchor.bounds, to: stage).insetBy(dx: -Self.room, dy: -Self.room)
        let played = current.played(at: now)
        changed(MagicKeyBurst.Moment(drops: current.burst.new.indices.map { current.burst.drop($0, at: played) }, sweeps: Self.sweeps(of: runs, at: now)))
        row?.show(runs, at: now, around: anchor, palette: palette)
        needsDisplay = true
    }

    static func sweeps(of runs: [MagicKeyBurstRun], at time: Double) -> [MagicKeyBurst.Sweep] {
        runs.compactMap { run in run.burst.sweep(at: run.played(at: time))?.dimmed(to: run.strength(at: time)) }
    }

    override public func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.translateBy(x: Self.room, y: Self.room)
        for run in runs {
            draw(run.burst, at: run.played(at: time), strength: run.strength(at: time), legends: run.replacedAt == nil, in: context)
        }
    }

    func draw(_ burst: MagicKeyBurst, at played: Double, strength: Double, legends: Bool, in context: CGContext) {
        let plate = burst.plate
        context.saveGState()
        context.addRect(plate.insetBy(dx: -Self.room, dy: -Self.room))
        for rect in burst.ringed { context.addPath(MagicKeyBurstBrush.rounded(rect.insetBy(dx: 1, dy: 1), MagicKeyLayout.plateRadius)) }
        context.clip(using: .evenOdd)
        drawAura(burst.aura(at: played) * strength, around: plate, in: context)
        for ring in burst.plateRings(at: played) {
            for rect in ring.spread > 0 ? [plate] : burst.ringed {
                let around = rect.insetBy(dx: -ring.spread, dy: -ring.spread)
                brush.draw(ring, on: MagicKeyBurstBrush.rounded(around, MagicKeyLayout.plateRadius + ring.spread), strength: strength, in: context)
            }
        }
        context.restoreGState()
        if legends { drawLegends(burst, at: played, in: context) }
        for (index, key) in burst.new.enumerated() {
            let cap = MagicKeyBurstBrush.rounded(key.cap.insetBy(dx: -1, dy: -1), key.cap.height * 0.1 + 1)
            brush.draw(burst.capRing(index, at: played), on: cap, strength: strength, in: context)
        }
        brush.drawStreaks(burst.streaks(at: played), strength: strength, in: context)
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

    private func drawLegends(_ burst: MagicKeyBurst, at played: Double, in context: CGContext) {
        for (index, key) in burst.old.enumerated() { draw(key, burst.oldLegend(index, at: played), in: context) }
        for (index, key) in burst.new.enumerated() { draw(key, burst.newLegend(index, at: played), in: context) }
    }

    private func draw(_ key: MagicKeyBurst.Key, _ glimpse: MagicKeyBurst.Glimpse, in context: CGContext) {
        guard glimpse.opacity > 0.004 else { return }
        context.saveGState()
        context.setAlpha(glimpse.opacity)
        context.translateBy(x: key.cap.midX, y: key.cap.midY + glimpse.drop)
        context.scaleBy(x: glimpse.scale, y: glimpse.scale)
        if glimpse.heat > 0.01 { context.setShadow(offset: .zero, blur: 11, color: palette.halo.cgColor(glimpse.heat)) }
        context.setFillColor(palette.ink(heat: glimpse.heat).cgColor())
        context.addPath(key.legend)
        context.fillPath()
        context.restoreGState()
    }
}
