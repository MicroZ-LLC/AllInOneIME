import AppKit

public final class MagicKeyRowLight: NSView {
    public static let overhang = CGSize(width: 10, height: 10)

    private var runs: [MagicKeyBurstRun] = []
    private var time = 0.0
    private var plate = CGRect.zero
    private var palette = MagicKeyBurstPalette(dark: true)

    override public init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        isHidden = true
        setAccessibilityElement(false)
        let mask = CALayer()
        mask.contents = Self.softEdges
        mask.contentsCenter = CGRect(x: 0.45, y: 0.45, width: 0.1, height: 0.1)
        layer?.mask = mask
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override public var isFlipped: Bool { true }
    override public func hitTest(_ point: NSPoint) -> NSView? { nil }

    override public func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.mask?.frame = bounds
        CATransaction.commit()
    }

    private static let softEdges = PanelLightPictures.picture(40, 40) { column, row in
        let near = Double(min(column, row, 39 - column, 39 - row)) + 0.5
        return (MagicKeyPalette.RGB(hex: 0xFFFFFF), Ease.inOut(near / 12))
    }

    public func reach(besidePlateOf width: CGFloat) -> CGFloat { bounds.width - 2 * Self.overhang.width - width }

    func show(_ runs: [MagicKeyBurstRun], at time: Double, around key: NSView, palette: MagicKeyBurstPalette) {
        let lit = runs.filter { !$0.burst.calm && $0.burst.effect != .stardust }
        guard !lit.isEmpty, window != nil, key.window === window else { return clear() }
        (self.runs, self.time, self.palette) = (lit, time, palette)
        plate = key.convert(key.bounds, to: self)
        isHidden = false
        needsDisplay = true
    }

    func clear() {
        runs = []
        isHidden = true
    }

    override public func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        for run in runs {
            draw(run.burst, at: run.played(at: time), strength: run.strength(at: time), around: plate, palette: palette, in: context)
        }
    }

    func draw(_ burst: MagicKeyBurst, at played: Double, strength: Double, around plate: CGRect, palette: MagicKeyBurstPalette, in context: CGContext) {
        let brush = MagicKeyBurstBrush(palette: palette)
        for wave in burst.rowWaves(at: played) {
            let around = plate.insetBy(dx: -wave.spread, dy: -wave.spread)
            brush.drawInOnePass(wave, on: MagicKeyBurstBrush.rounded(around, MagicKeyLayout.plateRadius + wave.spread), strength: strength, within: bounds, in: context)
        }
        let start = CGPoint(x: plate.maxX - 3, y: plate.midY)
        if let beam = burst.beam(at: played) {
            brush.drawBeam(beam, from: start, length: burst.beamLength, strength: strength, within: bounds, in: context)
        }
        brush.drawStreaks(burst.beamSparks(at: played, from: start), strength: strength, in: context)
    }
}
