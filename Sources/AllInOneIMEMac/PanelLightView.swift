import AppKit
import QuartzCore

public final class PanelLightView: NSView {
    public struct Place: Equatable {
        public var caret: CGRect
        public var reach: PanelLight.Reach
        public var ground: PanelLight.Ground
        public var ruled: Bool

        public init(caret: CGRect, reach: PanelLight.Reach, ground: PanelLight.Ground, ruled: Bool = false) {
            (self.caret, self.reach, self.ground, self.ruled) = (caret, reach, ground, ruled)
        }
    }

    private let sides = TopDownView(), glow = TopDownView(), lampSpot = NSView(), caretSpot = NSView(), ruleSpot = NSView()
    private let lamp = CALayer(), beam = CALayer(), veil = CALayer(), veilShape = CALayer(), dust = CALayer()
    private let caret = CALayer(), rule = CAGradientLayer(), edges = CAGradientLayer(), ends = CAGradientLayer()
    private let drifts = [CALayer(), CALayer()]
    private let motes = PanelMote.scattered()
    private var place: Place?
    private var shownText: Int?
    private var displayOptions: DisplayOptionEvents?
    public var displayOptionsChanged: (@MainActor () -> Void)?
    private var drawnGround: PanelLight.Ground?
    private var settling: DispatchWorkItem?
    private var moves = true

    private static var pictures: [PanelLight.Ground: PanelLightPictures] = [:]
    private static let driftSpeeds = [4.5, 10.5]
    private static let easing = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)
    private static let calm = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 24)

    override public init(frame: NSRect) {
        super.init(frame: frame)
        for view in [self, sides, glow, lampSpot, caretSpot, ruleSpot] { view.wantsLayer = true }
        [sides, caretSpot].forEach(addSubview)
        [glow, ruleSpot].forEach(sides.addSubview)
        glow.addSubview(lampSpot)
        layer?.masksToBounds = true
        for across in [rule, ends] { (across.startPoint, across.endPoint) = (CGPoint(x: 0, y: 0.5), CGPoint(x: 1, y: 0.5)) }
        for fade in [edges, ends] { fade.colors = [0, 1, 1, 0].map { CGColor(gray: 0, alpha: $0) } }
        edges.locations = [0, 0.3, 0.7, 1]
        glow.layer?.mask = edges
        sides.layer?.mask = ends
        veil.mask = veilShape
        drifts.forEach(veil.addSublayer)
        motes.forEach { dust.addSublayer($0.layer) }
        [beam, veil, dust].forEach(lamp.addSublayer)
        lampSpot.layer?.addSublayer(lamp)
        caretSpot.layer?.addSublayer(caret)
        ruleSpot.layer?.addSublayer(rule)
        displayOptions = DisplayOptionEvents { [weak self] in self?.displayOptionsChanged?() }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { nil }

    override public var isFlipped: Bool { true }

    override public func hitTest(_ point: NSPoint) -> NSView? { nil }

    public var isMoving: Bool { settling != nil }

    var isGliding: Bool { gliding.contains { $0.animation(forKey: "glide") != nil } }
    private var gliding: [CALayer] { [lamp, caret, rule] }

    var isFlaring: Bool { flaring.contains { $0.animation(forKey: "pulse") != nil } }
    private var flaring: [CALayer] { [beam, veil, dust] }

    var lampCentre: CGPoint { convert(CGPoint(x: lampSpot.bounds.midX, y: lampSpot.bounds.midY), from: lampSpot) }
    var caretCentre: CGPoint { convert(CGPoint(x: caretSpot.bounds.midX, y: caretSpot.bounds.midY), from: caretSpot) }

    public func show(_ next: Place, in area: NSRect, typed text: String, moves: Bool) {
        let previous = place, sameArea = frame == area, change = text.hashValue
        guard previous != next || shownText != change || !sameArea || self.moves != moves else { return }
        let glides =
            moves && sameArea && previous.map { abs($0.caret.midX - next.caret.midX) < 60 && $0.caret.midY == next.caret.midY } == true
        let pulses = moves && shownText != change
        (place, shownText, self.moves) = (next, change, moves)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frame = area
        if drawnGround != next.ground { color(on: next.ground) }
        arrange(next)
        if previous?.reach != next.reach { flaring.forEach { $0.removeAnimation(forKey: "pulse") } }
        if previous?.caret != next.caret || !sameArea { gliding.forEach { $0.removeAnimation(forKey: "glide") } }
        CATransaction.commit()
        if glides, let previous { glide(from: previous.caret.midX - next.caret.midX) }
        guard moves else { return still() }
        if pulses { pulse() }
        stir()
    }

    public func still() {
        moves = false
        settle()
        flaring.forEach { $0.removeAnimation(forKey: "pulse") }
        gliding.forEach { $0.removeAnimation(forKey: "glide") }
    }

    private func color(on ground: PanelLight.Ground) {
        drawnGround = ground
        let glow = ground.near
        caret.isHidden = ground == .page
        caret.backgroundColor = PanelLight.caret(dark: ground == .dark).cgColor()
        caret.shadowColor = glow.cgColor()
        rule.colors = [glow.cgColor(0), glow.cgColor(ground == .dark ? 0.8 : 0.6), glow.cgColor(0)]
        if let made = Self.pictures[ground] { return paint(made, on: ground) }
        Task { [weak self] in
            let made = await Task.detached(priority: .userInitiated) { PanelLightPictures.make(on: ground) }.value
            guard let made else { return }
            Self.pictures[ground] = made
            if let self, drawnGround == ground { paint(made, on: ground) }
        }
    }

    private func paint(_ made: PanelLightPictures, on ground: PanelLight.Ground) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        beam.contents = made.beam
        veilShape.contents = made.beam
        for (drift, speck) in zip(drifts, made.specks) {
            drift.sublayers = (0..<2).map { index in
                let tile = CALayer()
                tile.contents = speck
                tile.frame = CGRect(origin: CGPoint(x: CGFloat(index) * PanelLightPictures.tile.width, y: 0), size: PanelLightPictures.tile)
                return tile
            }
        }
        motes.forEach { $0.layer.contents = made.mote }
        CATransaction.commit()
    }

    private func arrange(_ place: Place) {
        let scale = place.caret.height / PanelBeam.caretHeight * 1.3, stretch = scale * place.reach.length
        let reach = (PanelBeam.lead + PanelBeam.length) * scale, spot = CGPoint(x: place.caret.midX, y: place.caret.midY)
        for part in [sides, glow] { part.frame = bounds }
        for fade in [edges, ends] { fade.frame = bounds }
        ends.locations = Self.sideFade(caret: spot.x, width: bounds.width).map { NSNumber(value: $0) }
        lampSpot.frame = CGRect(x: spot.x - reach, y: spot.y - bounds.height, width: 2 * reach, height: 2 * bounds.height)
        lamp.position = CGPoint(x: reach, y: bounds.height)
        let size = CGSize(width: PanelBeam.lead + PanelBeam.length, height: PanelBeam.height)
        for part in [beam, veil] {
            part.bounds = CGRect(origin: .zero, size: size)
            part.anchorPoint = CGPoint(x: PanelBeam.lead / size.width, y: 0.5)
            part.transform = CATransform3DMakeScale(stretch, scale, 1)
            part.opacity = Float(place.reach.strength) * (part === beam ? 0.86 : 0.95)
        }
        veilShape.frame = veil.bounds
        drifts.forEach { $0.frame = veil.bounds }
        dust.opacity = Float(place.reach.strength)
        motes.forEach { $0.settle(in: CGSize(width: PanelBeam.length * stretch, height: bounds.height)) }
        caretSpot.frame = place.caret
        caret.frame = CGRect(origin: .zero, size: place.caret.size)
        caret.cornerRadius = place.caret.width / 2
        caret.shadowPath = CGPath(rect: caret.bounds, transform: nil)
        (caret.shadowOpacity, caret.shadowRadius, caret.shadowOffset) = (0.9, 4, .zero)
        ruleSpot.isHidden = !place.ruled
        ruleSpot.frame = CGRect(x: place.caret.midX - 90, y: bounds.height - 1, width: 240, height: 1)
        rule.frame = ruleSpot.bounds
    }

    static func sideFade(caret: Double, width: Double) -> [Double] {
        guard width > 0 else { return [0, 0, 1, 1] }
        let left = max(caret, 0), right = max(width - caret, 0)
        return [min(left / 4, 2) / width, min(left / 2, 48) / width, 1 - min(right / 2, 48) / width, 1 - min(right / 4, 2) / width]
    }

    private func glide(from distance: CGFloat) {
        guard distance != 0 else { return }
        for part in gliding {
            let move = CABasicAnimation(keyPath: "transform.translation.x")
            move.fromValue = distance
            move.toValue = 0
            move.duration = PanelLight.glide
            move.timingFunction = Self.easing
            part.add(move, forKey: "glide")
        }
    }

    private func pulse() { flare(beam, from: min(beam.opacity * 1.22, 1), for: PanelLight.pulse) }

    public func arrive() {
        for part in flaring { flare(part, from: Float(PanelLight.arrival.strength), for: PanelLight.arrival.duration) }
    }

    private func flare(_ part: CALayer, from brightness: Float, for duration: Double) {
        let flare = CABasicAnimation(keyPath: "opacity")
        flare.fromValue = brightness
        flare.toValue = part.opacity
        flare.duration = duration
        flare.timingFunction = CAMediaTimingFunction(name: .easeOut)
        part.add(flare, forKey: "pulse")
    }

    private func stir() {
        settling?.cancel()
        if settling == nil {
            for (drift, speed) in zip(drifts, Self.driftSpeeds) { start(drift, speed: speed) }
            motes.forEach { $0.float(at: Self.calm) }
            let breath = CABasicAnimation(keyPath: "opacity")
            breath.fromValue = 1
            breath.toValue = 0.92
            breath.duration = PanelLight.breath
            breath.autoreverses = true
            breath.repeatCount = .infinity
            breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            breath.preferredFrameRateRange = Self.calm
            lamp.add(breath, forKey: "breath")
        }
        let work = DispatchWorkItem { [weak self] in self?.settle() }
        settling = work
        DispatchQueue.main.asyncAfter(deadline: .now() + PanelLight.rest, execute: work)
    }

    private func start(_ drift: CALayer, speed: Double) {
        let width = PanelLightPictures.tile.width,
            stopped = drift.value(forKeyPath: "sublayerTransform.translation.x") as? CGFloat ?? -width
        let move = CABasicAnimation(keyPath: "sublayerTransform.translation.x")
        move.fromValue = -width
        move.toValue = 0
        move.duration = width / speed
        move.repeatCount = .infinity
        move.preferredFrameRateRange = Self.calm
        move.timeOffset = Double(stopped + width) / speed
        drift.add(move, forKey: "drift")
    }

    private func settle() {
        settling?.cancel()
        settling = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for drift in drifts {
            drift.sublayerTransform =
                drift.presentation()?.sublayerTransform ?? CATransform3DMakeTranslation(-PanelLightPictures.tile.width, 0, 0)
            drift.removeAnimation(forKey: "drift")
        }
        motes.forEach { $0.stop() }
        lamp.removeAnimation(forKey: "breath")
        CATransaction.commit()
    }

    override public func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { settle() }
    }
}

private final class TopDownView: NSView {
    override var isFlipped: Bool { true }
}

extension MagicKeyPalette.RGB {
    func cgColor(_ alpha: Double = 1) -> CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }
}
