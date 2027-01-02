import AppKit
import QuartzCore

public final class VoiceLineView: NSView {
    public var look = VoiceLook() {
        didSet { if look != oldValue { lookChanged(from: oldValue) } }
    }
    public var level: () -> Double? = { nil }
    public var widthChanged: (CGFloat) -> Void = { _ in }
    public private(set) var wantedWidth = CGFloat(VoiceLine.restingWidth)

    private(set) var line = VoiceLine()
    let light = PanelLightView(frame: .zero)
    let hearingLight = PanelLightView(frame: .zero)
    let words = VoiceWordsView(frame: .zero)
    let caret = CALayer()
    private let caretSpot = NSView()
    private var link: CADisplayLink?
    private var steppedAt: CFTimeInterval?
    private var age = 0.0

    private static let lead = 16.0
    private static let caretHeight = 18.0

    override public init(frame: NSRect) {
        super.init(frame: frame)
        for view in [self, caretSpot] { view.wantsLayer = true }
        [light, hearingLight, words, caretSpot].forEach(addSubview)
        caretSpot.layer?.addSublayer(caret)
        (caret.shadowOpacity, caret.shadowRadius, caret.shadowOffset) = (0.9, 4, .zero)
        light.displayOptionsChanged = { [weak self] in self?.wake() }
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { nil }

    override public var isFlipped: Bool { true }
    override public var intrinsicContentSize: NSSize { NSSize(width: wantedWidth, height: VoiceLine.height) }
    override public func hitTest(_ point: NSPoint) -> NSView? { nil }

    override public func layout() {
        super.layout()
        arrange()
    }

    override public func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        wake()
    }

    override public func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { rest() } else { wake() }
    }

    private var isDark: Bool { effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
    var display: () -> VoiceDisplay = { .system }

    private func lookChanged(from old: VoiceLook) {
        if VoiceLine.showsText(look, age: 0) { words.text = look.text }
        if look.stage != old.stage {
            age = 0
            if look.stage == .placed, display() == VoiceDisplay(seesThrough: true, moves: true) { light.arrive() }
        }
        wake()
    }

    private func wake() {
        guard window != nil else { return }
        if link == nil {
            let link = displayLink(target: self, selector: #selector(step))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            self.link = link
        }
        arrange()
    }

    private func rest() {
        link?.invalidate()
        (link, steppedAt) = (nil, nil)
    }

    var isResting: Bool { link == nil }

    @objc private func step(_ link: CADisplayLink) {
        advance(by: min(link.targetTimestamp - (steppedAt ?? link.timestamp), 0.05), moves: display().moves)
        steppedAt = link.targetTimestamp
        if line.isSettled { rest() }
    }

    func advance(by elapsed: Double, moves: Bool) {
        age += elapsed
        line.advance(look, textWidth: words.width, heard: look.stage == .hearing ? level() : nil, age: age, by: elapsed, jumps: !moves)
        let width = CGFloat(line.width.rounded())
        if width != wantedWidth {
            wantedWidth = width
            invalidateIntrinsicContentSize()
            widthChanged(width)
        }
        arrange()
    }

    private func arrange() {
        let left = bounds.midX - line.width / 2, middle = bounds.midY, isHearing = look.stage == .hearing
        words.frame = NSRect(x: left, y: middle - VoiceLine.height / 2, width: line.width, height: VoiceLine.height)
        words.show(from: line.textX, to: line.caretX - 2)
        let wide = isHearing ? 3.0 : 2.0, tall = Self.caretHeight + 5 * line.loudness, x = left + line.caretX
        caretSpot.frame = NSRect(x: x - wide / 2, y: middle - tall / 2, width: wide, height: tall)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        caret.frame = CGRect(origin: .zero, size: caretSpot.frame.size)
        caret.cornerRadius = wide / 2
        caret.shadowPath = CGPath(rect: caret.bounds, transform: nil)
        let ink = caretInk
        (caret.backgroundColor, caret.shadowColor) = (ink, look.stage == .hearing || look.stage == .placed ? ink : ground.near.cgColor())
        CATransaction.commit()
        shine(from: x, to: left + line.width, middle: middle)
    }

    private func shine(from x: Double, to end: Double, middle: Double) {
        let display = display(), isHearing = look.stage == .hearing
        light.isHidden = !display.seesThrough || isHearing
        hearingLight.isHidden = !display.seesThrough || !isHearing
        let area = NSRect(x: x - Self.lead, y: middle - VoiceLine.height / 2, width: end - x + Self.lead, height: VoiceLine.height)
        let caret = CGRect(x: Self.lead - 1, y: (VoiceLine.height - Self.caretHeight) / 2, width: 2, height: Self.caretHeight)
        let reach = PanelLight.Reach(strength: Self.stepped(line.strength), length: Self.stepped(line.length))
        for (light, ground) in [(light, ground), (hearingLight, PanelLight.Ground.hearing(dark: isDark))] {
            let place = PanelLightView.Place(caret: caret, reach: reach, ground: ground)
            light.show(place, in: area, typed: look.text, moves: display.moves && !light.isHidden)
        }
    }

    private static func stepped(_ share: Double) -> Double { (share * 50).rounded() / 50 }

    private var ground: PanelLight.Ground { isDark ? .dark : .light }

    private var caretInk: CGColor {
        switch look.stage {
        case .idle, .settling, .kept: return PanelLight.caret(dark: isDark).cgColor()
        case .hearing: return PanelLight.hearingCaret(dark: isDark).cgColor()
        case .placed:
            var ink = NSColor.systemGreen.cgColor
            effectiveAppearance.performAsCurrentDrawingAppearance { ink = NSColor.systemGreen.cgColor }
            return ink
        }
    }
}

struct VoiceDisplay: Equatable {
    var seesThrough: Bool
    var moves: Bool

    @MainActor static var system: VoiceDisplay {
        let options = NSWorkspace.shared
        return VoiceDisplay(seesThrough: !options.accessibilityDisplayShouldIncreaseContrast && !options.accessibilityDisplayShouldReduceTransparency,
                            moves: !options.accessibilityDisplayShouldReduceMotion)
    }
}

final class VoiceWordsView: NSView {
    private static let font = NSFont.systemFont(ofSize: 15)
    private static let fade = 26.0

    var text = "" {
        didSet {
            guard text != oldValue else { return }
            width = text.isEmpty ? 0 : ceil((text as NSString).size(withAttributes: [.font: Self.font]).width)
            needsDisplay = true
        }
    }
    private(set) var width = 0.0
    private(set) var shown = 0.0...0.0

    override var isFlipped: Bool { true }

    func show(from start: Double, to end: Double) {
        let next = start...max(start, end)
        guard next != shown else { return }
        shown = next
        needsDisplay = true
    }

    var isCut: Bool { shown.lowerBound < VoiceLine.inset - 1 }

    override func draw(_ dirtyRect: NSRect) {
        guard !text.isEmpty, shown.upperBound > 0, let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        context.clip(to: CGRect(x: 0, y: 0, width: shown.upperBound, height: bounds.height))
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        defer {
            context.endTransparencyLayer()
            context.restoreGState()
        }
        let line = NSAttributedString(string: text, attributes: [.font: Self.font, .foregroundColor: NSColor.labelColor])
        line.draw(at: CGPoint(x: shown.lowerBound, y: (bounds.height - line.size().height) / 2))
        guard isCut else { return }
        let clearing = [CGColor(gray: 0, alpha: 1), CGColor(gray: 0, alpha: 0)] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: clearing, locations: [0, 1]) else { return }
        context.setBlendMode(.destinationOut)
        context.drawLinearGradient(gradient, start: CGPoint(x: 8, y: 0), end: CGPoint(x: 8 + Self.fade, y: 0), options: .drawsBeforeStartLocation)
    }
}
