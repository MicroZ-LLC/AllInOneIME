import AppKit
import QuartzCore

public final class SettingsRingView: NSView {
    private let stage = CALayer(), pill = CALayer(), label = CALayer(), ring = CALayer(), swell = CALayer(), flash = CALayer()
    private let flow = CAGradientLayer(), wave = CAGradientLayer(), gear = CAGradientLayer()
    private let ringShape = CALayer(), gearShape = CALayer()
    private var text = "", dark: Bool?, scale: CGFloat = 0
    private var moves = true
    private var settling: DispatchWorkItem?
    private var displayOptions: DisplayOptionEvents?
    public var displayOptionsChanged: (@MainActor () -> Void)?
    public private(set) var isOpen = false
    public private(set) var reach: CGFloat = 0 { didSet { if reach != oldValue { reachChanged?() } } }
    public var reachChanged: (@MainActor () -> Void)?
    private var following: CADisplayLink?
    private var arriving: DispatchWorkItem?

    private static let pictures = (dark: SettingsRing.picture(SettingsRing.flashColor(dark: true)),
                                   light: SettingsRing.picture(SettingsRing.flashColor(dark: false)))
    private static let easing = CAMediaTimingFunction(controlPoints: Float(SettingsRing.easing.0), Float(SettingsRing.easing.1),
                                                      Float(SettingsRing.easing.2), Float(SettingsRing.easing.3))
    private static let calm = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 24)

    override public init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for round in [flow, wave] {
            round.type = .conic
            (round.startPoint, round.endPoint) = (CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.5, y: 0))
        }
        wave.colors = SettingsRing.swells().map { CGColor(gray: 0, alpha: $0) }
        (gear.startPoint, gear.endPoint) = (CGPoint(x: 0.25, y: 1), CGPoint(x: 0.6, y: 0))
        gear.mask = gearShape
        gearShape.contentsGravity = .resizeAspect
        ringShape.contents = Self.pictures.dark
        flash.opacity = 0
        ring.mask = ringShape
        swell.mask = wave
        swell.addSublayer(flow)
        ring.addSublayer(swell)
        ring.opacity = SettingsRing.brightness.calm
        pill.masksToBounds = true
        (pill.anchorPoint, pill.opacity, label.opacity) = (CGPoint(x: 1, y: 0.5), 0, 0)
        pill.addSublayer(label)
        [pill, ring, flash, gear].forEach(stage.addSublayer)
        layer?.addSublayer(stage)
        displayOptions = DisplayOptionEvents { [weak self] in self?.displayOptionsChanged?() }
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { nil }

    override public func hitTest(_ point: NSPoint) -> NSView? { nil }

    public var isMoving: Bool { settling != nil || flow.animation(forKey: "turn") != nil }

    public static func openWidth(_ label: String) -> CGFloat {
        SettingsRing.labelLead + SettingsRingWord.size(label).width + SettingsRing.labelGap + SettingsRing.side
    }

    public static func size(for label: String) -> CGSize {
        CGSize(width: openWidth(label) + 2 * SettingsRing.room, height: SettingsRing.side + 2 * SettingsRing.room)
    }

    public static func frame(for label: String, button: CGRect) -> CGRect {
        let size = size(for: label)
        return CGRect(x: button.midX + SettingsRing.side / 2 + SettingsRing.room - size.width, y: button.midY - size.height / 2,
                      width: size.width, height: size.height)
    }

    public func show(_ label: String, dark: Bool, moves: Bool) {
        let scale = window?.backingScaleFactor ?? 2, appears = self.dark == nil
        self.moves = moves
        guard text != label || self.dark != dark || self.scale != scale else { return stillUnlessMoving() }
        (text, self.dark, self.scale) = (label, dark, scale)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        color(dark: dark)
        arrange()
        CATransaction.commit()
        if following == nil { reach = fullReach }
        if appears { flowForAWhile() }
        stillUnlessMoving()
    }

    private func stillUnlessMoving() {
        if !moves { still() }
    }

    public func open(_ open: Bool) {
        guard open != isOpen else { return }
        isOpen = open
        CATransaction.begin()
        CATransaction.setDisableActions(!moves)
        CATransaction.setAnimationDuration(SettingsRing.opening)
        CATransaction.setAnimationTimingFunction(Self.easing)
        stretch()
        CATransaction.commit()
        followPill()
        guard moves else { return }
        if open { flow(for: nil) } else { flowForAWhile() }
    }

    private var fullReach: CGFloat { isOpen ? Self.openWidth(text) - SettingsRing.side : 0 }

    private func followPill() {
        stopFollowing()
        guard moves, window != nil else { return reach = fullReach }
        let link = displayLink(target: self, selector: #selector(pillMoved))
        following = link
        link.add(to: .main, forMode: .common)
        let arrival = DispatchWorkItem { [weak self] in self?.pillArrived() }
        arriving = arrival
        DispatchQueue.main.asyncAfter(deadline: .now() + SettingsRing.opening, execute: arrival)
    }

    @objc private func pillMoved(_ link: CADisplayLink) {
        reach = max((pill.presentation() ?? pill).bounds.width - SettingsRing.side, 0)
    }

    private func pillArrived() {
        stopFollowing()
        reach = fullReach
    }

    private func stopFollowing() {
        arriving?.cancel()
        arriving = nil
        following?.invalidate()
        following = nil
    }

    public func press() {
        guard moves else { return }
        let light = CAKeyframeAnimation(keyPath: "opacity"), dip = CAKeyframeAnimation(keyPath: "transform.scale")
        (light.values, light.keyTimes, light.duration) = ([0, 0.9, 0], [0, 0.18, 1], SettingsRing.flash)
        (dip.values, dip.keyTimes, dip.duration) = ([1, 0.94, 1], [0, 0.4, 1], SettingsRing.press)
        for animation in [light, dip] { animation.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)] }
        flash.add(light, forKey: "press")
        stage.add(dip, forKey: "press")
    }

    public func still() {
        moves = false
        settle()
        [stage, pill, label, ring, flash, gear].forEach { $0.removeAllAnimations() }
        stopFollowing()
        reach = fullReach
    }

    private func color(dark: Bool) {
        flow.colors = SettingsRing.colors(dark: dark).map { $0.cgColor() }
        gear.colors = SettingsRing.metal(dark: dark).map { $0.cgColor() }
        flash.contents = dark ? Self.pictures.dark : Self.pictures.light
        let ground = SettingsRing.pill(dark: dark)
        pill.backgroundColor = ground.color.cgColor(ground.alpha)
        label.contentsScale = scale
        label.contents = SettingsRingWord.picture(text, dark: dark).layerContents(forContentsScale: scale)
        let look = NSImage.SymbolConfiguration(pointSize: SettingsRing.gear, weight: .medium)
        let symbol = NSImage(systemSymbolName: "gearshape.fill", accessibilityDescription: nil)?.withSymbolConfiguration(look)
        gearShape.contentsScale = scale
        gearShape.contents = symbol?.layerContents(forContentsScale: scale)
    }

    private func arrange() {
        let side = SettingsRing.side, around = side + 2 * SettingsRing.room, size = Self.size(for: text)
        let middle = CGPoint(x: size.width - around / 2, y: size.height / 2)
        stage.bounds = CGRect(origin: .zero, size: size)
        stage.anchorPoint = CGPoint(x: middle.x / size.width, y: 0.5)
        stage.position = middle
        for part in [ring, flash] { part.frame = CGRect(x: middle.x - around / 2, y: 0, width: around, height: around) }
        for part in [swell, flow, wave, ringShape] {
            part.bounds = ring.bounds
            part.position = CGPoint(x: ring.bounds.midX, y: ring.bounds.midY)
        }
        gear.bounds = CGRect(x: 0, y: 0, width: SettingsRing.gear, height: SettingsRing.gear)
        gear.position = middle
        gearShape.frame = gear.bounds
        pill.position = CGPoint(x: middle.x + side / 2, y: middle.y)
        pill.cornerRadius = side / 2
        let words = SettingsRingWord.size(text)
        label.frame = CGRect(x: -(side + SettingsRing.labelGap + words.width), y: ((side - words.height) / 2).rounded(), width: words.width, height: words.height)
        stretch()
    }

    private func stretch() {
        let width = isOpen ? Self.openWidth(text) : SettingsRing.side
        pill.bounds = CGRect(x: -width, y: 0, width: width, height: SettingsRing.side)
        (pill.opacity, label.opacity) = isOpen ? (1, 1) : (0, 0)
        ring.opacity = isOpen ? SettingsRing.brightness.open : SettingsRing.brightness.calm
        gear.transform = CATransform3DMakeRotation(isOpen ? -.pi / 4 : 0, 0, 0, 1)
    }

    private func flowForAWhile() { flow(for: PanelLight.rest) }

    private func flow(for seconds: Double?) {
        settling?.cancel()
        settling = nil
        guard moves else { return }
        turn(flow, seconds: isOpen ? SettingsRing.turn.open : SettingsRing.turn.calm)
        turn(wave, seconds: isOpen ? SettingsRing.swell.open : SettingsRing.swell.calm)
        guard let seconds else { return }
        let work = DispatchWorkItem { [weak self] in self?.settle() }
        settling = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    private func turn(_ layer: CALayer, seconds: Double) {
        let start = Self.angle(of: layer), turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = start
        turn.toValue = start - 2 * .pi
        turn.duration = seconds
        turn.repeatCount = .infinity
        turn.preferredFrameRateRange = Self.calm
        layer.add(turn, forKey: "turn")
    }

    private func settle() {
        settling?.cancel()
        settling = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in [flow, wave] {
            layer.transform = CATransform3DMakeRotation(Self.angle(of: layer), 0, 0, 1)
            layer.removeAnimation(forKey: "turn")
        }
        CATransaction.commit()
    }

    override public func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window == nil else { return }
        stopFollowing()
        settle()
    }

    private static func angle(of layer: CALayer) -> CGFloat {
        (layer.presentation() ?? layer).value(forKeyPath: "transform.rotation.z") as? CGFloat ?? 0
    }
}
