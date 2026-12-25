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

    private let lamp = CALayer(), beam = CALayer(), veil = CALayer(), veilShape = CALayer(), caret = CALayer()
    private let rule = CAGradientLayer(), motes = CAEmitterLayer()
    private let drifts = [CALayer(), CALayer()]
    private var place: Place?
    private var typed: String?
    private var drawnGround: PanelLight.Ground?
    private var settling: DispatchWorkItem?
    private var moves = true

    private static var pictures: [PanelLight.Ground: PanelLightPictures] = [:]
    private static let driftSpeeds = [4.5, 10.5]
    private static let easing = CAMediaTimingFunction(controlPoints: 0.22, 1, 0.36, 1)

    override public init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        rule.startPoint = CGPoint(x: 0, y: 0.5)
        rule.endPoint = CGPoint(x: 1, y: 0.5)
        veil.mask = veilShape
        drifts.forEach(veil.addSublayer)
        [beam, veil, motes, caret].forEach(lamp.addSublayer)
        layer?.addSublayer(rule)
        layer?.addSublayer(lamp)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { nil }

    override public func hitTest(_ point: NSPoint) -> NSView? { nil }

    public var isMoving: Bool { settling != nil }

    public func show(_ next: Place, in area: NSRect, typed text: String, moves: Bool) {
        let previous = place, sameArea = frame == area
        guard previous != next || typed != text || !sameArea || self.moves != moves else { return }
        let glides = moves && sameArea && previous.map { abs($0.caret.midX - next.caret.midX) < 60 && $0.caret.midY == next.caret.midY } == true
        let pulses = moves && typed != text
        (place, typed, self.moves) = (next, text, moves)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frame = area
        if drawnGround != next.ground { color(on: next.ground) }
        arrange(next)
        CATransaction.commit()
        if glides, let previous { glide(from: previous.caret.midX - next.caret.midX) }
        guard moves else { return settle() }
        if pulses { pulse() }
        stir()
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
        motes.emitterCells = [Self.mote(made.mote)]
        motes.renderMode = ground == .dark ? .additive : .unordered
        CATransaction.commit()
    }

    private static func mote(_ picture: CGImage) -> CAEmitterCell {
        let cell = CAEmitterCell()
        cell.contents = picture
        cell.contentsScale = PanelLightPictures.pixels
        cell.birthRate = 13
        (cell.lifetime, cell.lifetimeRange) = (5.5, 2.5)
        (cell.velocity, cell.velocityRange) = (7, 5)
        cell.emissionRange = 0.7
        (cell.scale, cell.scaleRange) = (0.24, 0.2)
        cell.color = CGColor(gray: 1, alpha: 0.7)
        (cell.alphaRange, cell.alphaSpeed) = (0.3, -0.12)
        return cell
    }

    private func arrange(_ place: Place) {
        let flipped = layer?.contentsAreFlipped() ?? false
        let y = flipped ? place.caret.midY : bounds.height - place.caret.midY
        let scale = place.caret.height / PanelBeam.caretHeight * 1.15, stretch = scale * place.reach.length
        lamp.position = CGPoint(x: place.caret.midX, y: y)
        lamp.opacity = 1
        let size = CGSize(width: PanelBeam.lead + PanelBeam.length, height: PanelBeam.height)
        for part in [beam, veil] {
            part.bounds = CGRect(origin: .zero, size: size)
            part.anchorPoint = CGPoint(x: PanelBeam.lead / size.width, y: 0.5)
            part.position = .zero
            part.transform = CATransform3DMakeScale(stretch, scale, 1)
            part.opacity = Float(place.reach.strength) * (part === beam ? 0.86 : 0.72)
        }
        veilShape.frame = veil.bounds
        drifts.forEach { $0.frame = veil.bounds }
        motes.frame = .zero
        motes.emitterShape = .rectangle
        motes.emitterPosition = CGPoint(x: PanelBeam.length * stretch * 0.24, y: 0)
        motes.emitterSize = CGSize(width: PanelBeam.length * stretch * 0.4, height: bounds.height * 0.72)
        motes.opacity = Float(place.reach.strength)
        caret.bounds = CGRect(origin: .zero, size: place.caret.size)
        caret.position = .zero
        caret.cornerRadius = place.caret.width / 2
        (caret.shadowOpacity, caret.shadowRadius, caret.shadowOffset) = (0.9, 5, .zero)
        rule.isHidden = !place.ruled
        rule.frame = CGRect(x: place.caret.midX - 90, y: flipped ? bounds.height - 1 : 0, width: 240, height: 1)
    }

    private func glide(from distance: CGFloat) {
        guard distance != 0 else { return }
        for part in [lamp, rule] {
            let move = CABasicAnimation(keyPath: "transform.translation.x")
            move.fromValue = distance
            move.toValue = 0
            move.duration = PanelLight.glide
            move.timingFunction = Self.easing
            part.add(move, forKey: "glide")
        }
    }

    private func pulse() {
        let flare = CABasicAnimation(keyPath: "opacity")
        flare.fromValue = min(beam.opacity * 1.22, 1)
        flare.toValue = beam.opacity
        flare.duration = PanelLight.pulse
        flare.timingFunction = CAMediaTimingFunction(name: .easeOut)
        beam.add(flare, forKey: "pulse")
    }

    private func stir() {
        settling?.cancel()
        if settling == nil {
            for (drift, speed) in zip(drifts, Self.driftSpeeds) { start(drift, speed: speed) }
            motes.birthRate = 1
            let breath = CABasicAnimation(keyPath: "opacity")
            breath.fromValue = 1
            breath.toValue = 0.92
            breath.duration = PanelLight.breath
            breath.autoreverses = true
            breath.repeatCount = .infinity
            breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            lamp.add(breath, forKey: "breath")
        }
        let work = DispatchWorkItem { [weak self] in self?.settle() }
        settling = work
        DispatchQueue.main.asyncAfter(deadline: .now() + PanelLight.rest, execute: work)
    }

    private func start(_ drift: CALayer, speed: Double) {
        let width = PanelLightPictures.tile.width, stopped = drift.value(forKeyPath: "sublayerTransform.translation.x") as? CGFloat ?? -width
        let move = CABasicAnimation(keyPath: "sublayerTransform.translation.x")
        move.fromValue = -width
        move.toValue = 0
        move.duration = width / speed
        move.repeatCount = .infinity
        move.timeOffset = Double(stopped + width) / speed
        drift.add(move, forKey: "drift")
    }

    private func settle() {
        settling?.cancel()
        settling = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for drift in drifts {
            drift.sublayerTransform = drift.presentation()?.sublayerTransform ?? CATransform3DMakeTranslation(-PanelLightPictures.tile.width, 0, 0)
            drift.removeAnimation(forKey: "drift")
        }
        motes.birthRate = 0
        lamp.removeAnimation(forKey: "breath")
        CATransaction.commit()
    }

    override public func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { settle() }
    }
}

extension MagicKeyPalette.RGB {
    func cgColor(_ alpha: Double = 1) -> CGColor { CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }
}
