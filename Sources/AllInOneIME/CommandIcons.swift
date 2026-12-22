import AllInOneIMECore
import AppKit
import os
import QuartzCore

enum CommandIcons {
    static func icon(for command: Command) -> CandidateView.Icon { CandidateView.Icon(IconToken.command(command)) }

    static func icon(for plugin: InstalledPlugin) -> CandidateView.Icon { CandidateView.Icon(IconToken.plugin(plugin)) }

    static func icon(for script: ScriptCommand) -> CandidateView.Icon { CandidateView.Icon(IconToken.script(script)) }

    static let scripts = CandidateView.Icon(symbol: "terminal.fill", color: .systemTeal)

    private static var images: [String: (date: Date?, image: NSImage?)] = [:]

    static func image(_ path: String) -> NSImage? {
        let date = FileDate.own(path)
        if let known = images[path], known.date == date { return known.image }
        let image = date == nil ? nil : NSImage(contentsOfFile: path)
        images[path] = (date, image)
        return image
    }

    static func icon(for custom: CustomCommand) -> CandidateView.Icon { CandidateView.Icon(IconToken.custom(custom)) }

    static let input = CandidateView.Icon(symbol: "keyboard.fill", color: .systemGray)
    static let translate = CandidateView.Icon(symbol: "translate", color: .systemBlue)
    static let commands = CandidateView.Icon(symbol: "command", color: .systemIndigo)
    static let plugins = CandidateView.Icon(symbol: "puzzlepiece.extension.fill", color: .systemPink)
    static let provider = CandidateView.Icon(symbol: "cpu.fill", color: .systemTeal)
    static var agent: CandidateView.Icon { icon(for: .agent) }
    static let advanced = CandidateView.Icon(symbol: "gearshape.2.fill", color: .systemGray)

    static func icon(for progress: AgentSession.Progress) -> CandidateView.Icon { CandidateView.Icon(IconToken.progress(progress)) }

    static func color(_ name: String?) -> NSColor? { IconToken.Color.named(name).map(NSColor.icon) }
}

extension CandidateView.Icon {
    init(_ token: IconToken) {
        let color = NSColor.icon(token.color), fallback = token.fallback.appleSymbol
        switch token.glyph {
        case let .builtin(builtin):
            self.init(symbol: builtin.appleSymbol, color: color)
        case let .symbol(name, _):
            self.init(symbol: NSImage(systemSymbolName: name, accessibilityDescription: nil) == nil ? fallback : name, color: color)
        case let .emoji(emoji, _):
            self.init(symbol: fallback, color: color, emoji: emoji)
        case let .image(path, _):
            self.init(symbol: fallback, color: color, image: CommandIcons.image(path) != nil ? path : nil)
        case let .item(path, _):
            self.init(symbol: fallback, color: color, item: path)
        }
        tone = token.color
    }
}

extension CandidateView {
    private struct SymbolKey: Hashable {
        var name: String
        var pointSize: CGFloat
        var color: NSColor
        var dark: Bool
        var cutOut: Bool
    }
    private static var symbols: [SymbolKey: NSImage] = [:]

    static func symbol(_ name: String, pointSize: CGFloat, color: NSColor, dark: Bool, cutOut: Bool = false) -> NSImage? {
        let key = SymbolKey(name: name, pointSize: pointSize, color: color, dark: dark, cutOut: cutOut)
        if let image = symbols[key] { return image }
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
            .applying(cutOut ? .preferringMonochrome() : NSImage.SymbolConfiguration(paletteColors: [color]))
        guard let plain = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) else {
            return nil
        }
        let image = cutOut ? tinted(plain, color) : plain
        if symbols.count > 200 { symbols.removeAll(keepingCapacity: true) }
        symbols[key] = image
        return image
    }

    private static func tinted(_ image: NSImage, _ color: NSColor) -> NSImage {
        NSImage(size: image.size, flipped: false) { frame in
            image.draw(in: frame)
            color.setFill()
            frame.fill(using: .sourceAtop)
            return true
        }
    }
}

extension CandidateView {
    func statusString() -> NSAttributedString? {
        Self.status(plainStatusString(), icon: model.statusIcon, scale: window?.backingScaleFactor ?? 2)
    }

    private func plainStatusString() -> NSAttributedString? {
        switch model.status {
        case .none:
            return nil
        case let .loading(text):
            guard model.pending == 0 || model.transcript else { return nil }
            return NSAttributedString(string: text, attributes: [
                .font: Fonts.status, .foregroundColor: Self.quietNow,
            ])
        case let .hint(text):
            return NSAttributedString(string: text, attributes: [
                .font: Fonts.status, .foregroundColor: NSColor.labelColor,
            ])
        case .list:
            return NSAttributedString(string: model.statusText ?? "", attributes: [
                .font: Fonts.status, .foregroundColor: NSColor.labelColor,
            ])
        case let .error(message):
            return NSAttributedString(string: "⚠︎ \(message)", attributes: [
                .font: Fonts.status, .foregroundColor: NSColor.systemRed,
            ])
        }
    }

    static func status(_ text: NSAttributedString?, icon: PanelModel.StatusIcon?, scale: CGFloat) -> NSAttributedString? {
        guard let text, icon != nil else { return text }
        let font = Fonts.status, height = VoiceBars.height(font)
        let room = NSSize(width: VoiceBars.width(height: height, scale: scale) + VoiceBars.gap, height: height)
        let attachment = NSTextAttachment()
        attachment.image = NSImage(size: room, flipped: false) { _ in true }
        attachment.bounds = NSRect(origin: NSPoint(x: 0, y: VoiceBars.middle(font) - height / 2), size: room)
        let line = NSMutableAttributedString(attachment: attachment)
        line.addAttribute(.font, value: font, range: NSRange(location: 0, length: line.length))
        line.append(text)
        return line
    }

    func placeVoiceBars(status frame: NSRect?) {
        let bars = voiceBars
        guard let frame, let icon = model.statusIcon, let text = statusString() else {
            bars?.icon = nil
            return
        }
        let view = bars ?? VoiceBarsView()
        if bars == nil { addSubview(view) }
        let font = Fonts.status, height = VoiceBars.height(font)
        view.frame = NSRect(x: frame.minX, y: frame.minY, width: VoiceBars.width(height: height, scale: window?.backingScaleFactor ?? 2),
                            height: frame.height)
        (view.markHeight, view.midY) = (height, Self.firstBaseline(text) - VoiceBars.middle(font))
        view.icon = icon
        view.needsDisplay = true
    }

    func voiceBarsShown(_ shown: Bool) { voiceBars?.shown = shown }

    private var voiceBars: VoiceBarsView? { subviews.lazy.compactMap { $0 as? VoiceBarsView }.first }

    private static func firstBaseline(_ text: NSAttributedString) -> CGFloat {
        laidOut(text) { layout, _ in
            let glyph = min(1, layout.numberOfGlyphs - 1)
            guard glyph >= 0 else { return 0 }
            return layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY + layout.location(forGlyphAt: glyph).y
        }
    }
}

extension CandidateView {
    static func inputLine(_ text: String) -> NSAttributedString {
        let line = NSMutableAttributedString(string: text, attributes: [.font: Fonts.candidate, .foregroundColor: NSColor.labelColor])
        let caret = (text as NSString).range(of: "▏")
        if caret.location != NSNotFound { line.addAttributes([.foregroundColor: NSColor.controlAccentColor, .kern: 3 - width("▏", Fonts.candidate)], range: caret) }
        return line
    }

    static func laidOut<T>(_ text: NSAttributedString, _ body: (NSLayoutManager, NSTextContainer) -> T) -> T {
        let storage = NSTextStorage(attributedString: text), layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: Metrics.maxTextWidth, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        return withExtendedLifetime(storage) { body(layout, container) }
    }

    static func boundary(in input: PanelModel.Input, at point: NSPoint) -> Int {
        laidOut(inputLine(input.line)) { layout, container in
            guard layout.numberOfGlyphs > 0 else { return 0 }
            var fraction: CGFloat = 0
            let glyph = layout.glyphIndex(for: point, in: container, fractionOfDistanceThroughGlyph: &fraction)
            let characters = layout.characterRange(forGlyphRange: NSRange(location: glyph, length: 1), actualGlyphRange: nil)
            return input.boundary(atDrawn: fraction < 0.5 ? characters.lowerBound : characters.upperBound)
        }
    }
}

extension CandidateView {
    static func fitted(_ text: NSAttributedString, width: CGFloat) -> NSAttributedString {
        guard text.length > 0, ceil(text.size().width) > width else { return text }
        let string = text.string as NSString
        var ends: [Int] = [0]
        string.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: .byComposedCharacterSequences) {
            _, range, _, _ in ends.append(range.upperBound)
        }
        func cut(_ end: Int) -> NSAttributedString {
            var end = end
            while end > 0, let scalar = Unicode.Scalar(string.character(at: end - 1)), CharacterSet.whitespaces.contains(scalar) { end -= 1 }
            let out = NSMutableAttributedString(attributedString: text.attributedSubstring(from: NSRange(location: 0, length: end)))
            out.append(NSAttributedString(string: "…", attributes: text.attributes(at: max(end - 1, 0), effectiveRange: nil)))
            return out
        }
        var low = 0, high = ends.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if ceil(cut(ends[mid]).size().width) <= width { low = mid } else { high = mid - 1 }
        }
        return cut(ends[low])
    }
}

final class ShimmerView: NSView {
    private let gradient = CAGradientLayer()
    private let mask = CAShapeLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)
        gradient.mask = mask
        layer?.addSublayer(gradient)
        let sweep = CABasicAnimation(keyPath: "locations")
        sweep.fromValue = [-0.6, -0.3, 0]
        sweep.toValue = [1, 1.3, 1.6]
        sweep.duration = 1.4
        sweep.repeatCount = .infinity
        gradient.add(sweep, forKey: "sweep")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func update(bars: [NSRect], dark: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = bounds
        let light = NSColor.white.withAlphaComponent(dark ? 0.1 : 0.55).cgColor, clear = NSColor.white.withAlphaComponent(0).cgColor
        gradient.colors = [clear, light, clear]
        let path = CGMutablePath()
        let flipped = gradient.contentsAreFlipped()
        for bar in bars {
            let rect = CGRect(x: bar.minX, y: flipped ? bar.minY : bounds.height - bar.maxY, width: bar.width, height: bar.height)
            path.addRoundedRect(in: rect, cornerWidth: bar.height / 2, cornerHeight: bar.height / 2)
        }
        mask.path = path
        CATransaction.commit()
    }
}

enum VoiceBars {
    static let lefts: [CGFloat] = [2.6, 6.7, 10.7, 14.7, 18.8]
    static let heights: [CGFloat] = [6, 13, 19, 11, 5]
    static let tallest: CGFloat = 19
    static let barWidth: CGFloat = 2.6
    static let period = 1.1, stagger = 0.15
    static let low: CGFloat = 0.45
    static let quiet: CGFloat = 0.3
    static let gap: CGFloat = 5.5

    static func height(_ font: NSFont) -> CGFloat {
        let center = middle(font)
        return min(font.pointSize + 1, 2 * min(font.ascender - center, center - font.descender))
    }

    static func middle(_ font: NSFont) -> CGFloat { font.capHeight / 2 }

    static func shares(listening: Bool, time: Double, level: Double? = nil, reduceMotion: Bool = false) -> [CGFloat] {
        guard listening else { return heights.map { _ in low } }
        guard !reduceMotion else { return heights.map { _ in 1 } }
        return heights.indices.map { index in
            let wave = CGFloat(1 - cos(2 * .pi * (time - stagger * Double(index)) / period)) / 2
            guard let level else { return low + (1 - low) * wave }
            return quiet + (1 - quiet) * CGFloat(min(max(level, 0), 1)) * (0.8 + 0.2 * wave)
        }
    }

    private static func columns(height: CGFloat, scale: CGFloat) -> (width: CGFloat, pitch: CGFloat, scale: CGFloat) {
        let scale = max(scale, 2), unit = height / tallest * scale
        let pitch = max(2, ((lefts[lefts.count - 1] - lefts[0]) / CGFloat(lefts.count - 1) * unit).rounded())
        return (min(pitch - 1, max(1, (barWidth * unit).rounded())), pitch, scale)
    }

    static func width(height: CGFloat, scale: CGFloat) -> CGFloat {
        let columns = columns(height: height, scale: scale)
        return (columns.pitch * CGFloat(heights.count - 1) + columns.width) / columns.scale
    }

    static func rects(_ shares: [CGFloat], midY: CGFloat, height: CGFloat, scale: CGFloat) -> [CGRect] {
        let (width, pitch, scale) = columns(height: height, scale: scale), mid = (midY * scale).rounded() / scale
        return zip(heights, shares).enumerated().map { index, bar in
            let barHeight = bar.0 / tallest * height * bar.1
            return CGRect(x: CGFloat(index) * pitch / scale, y: mid - barHeight / 2, width: width / scale, height: barHeight)
        }
    }
}

final class VoiceBarsView: NSView {
    var icon: PanelModel.StatusIcon? {
        didSet {
            guard icon != oldValue else { return }
            if icon == .listening { startedAt = CACurrentMediaTime() }
            update()
        }
    }
    var shown = false {
        didSet { if shown != oldValue { update() } }
    }
    var midY: CGFloat = 0
    var markHeight: CGFloat = 0
    var startedAt = CACurrentMediaTime()
    private var link: CADisplayLink?

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        update()
    }

    private func update() {
        needsDisplay = true
        let moving = icon == .listening && shown && window != nil && !CandidateView.reducesMotion
        if moving, link == nil {
            let link = displayLink(target: self, selector: #selector(step))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            link.add(to: .main, forMode: .common)
            self.link = link
        } else if !moving, let link {
            link.invalidate()
            self.link = nil
        }
    }

    @objc private func step(_ link: CADisplayLink) {
        if window == nil || CandidateView.reducesMotion { update() } else { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let icon else { return }
        let listening = icon == .listening
        let shares = VoiceBars.shares(listening: listening, time: CACurrentMediaTime() - startedAt,
                                      level: listening ? VoiceLevel.current : nil, reduceMotion: CandidateView.reducesMotion)
        let scale = NSGraphicsContext.current.map { abs($0.cgContext.userSpaceToDeviceSpaceTransform.a) } ?? 2
        (listening ? NSColor.systemRed : .secondaryLabelColor).setFill()
        for bar in VoiceBars.rects(shares, midY: midY, height: markHeight, scale: scale) {
            let radius = min(bar.width, bar.height) / 2
            NSBezierPath(roundedRect: bar, xRadius: radius, yRadius: radius).fill()
        }
    }
}

enum VoiceLevel {
    private static let latest = OSAllocatedUnfairLock<(level: Double, at: CFTimeInterval)?>(initialState: nil)

    static var current: Double? {
        guard let latest = latest.withLock({ $0 }), CACurrentMediaTime() - latest.at < 0.3 else { return nil }
        return latest.level
    }

    static func heard(_ level: Double?) {
        let now = CACurrentMediaTime()
        latest.withLock { $0 = level.map { ($0, now) } }
    }
}

extension NSColor {
    static func icon(_ color: IconToken.Color) -> NSColor {
        switch color {
        case .red: return .systemRed
        case .orange: return .systemOrange
        case .yellow: return .systemYellow
        case .green: return .systemGreen
        case .mint: return .systemMint
        case .teal: return .systemTeal
        case .cyan: return .systemCyan
        case .blue: return .systemBlue
        case .indigo: return .systemIndigo
        case .purple: return .systemPurple
        case .pink: return .systemPink
        case .brown: return .systemBrown
        case .gray: return .systemGray
        case let .grayscale(white): return NSColor(white: CGFloat(white), alpha: 1)
        case let .rgb(red, green, blue):
            return NSColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
        }
    }
}

extension NSColor {
    convenience init(_ rgb: IconTone.RGB) {
        self.init(srgbRed: CGFloat(rgb.red) / 255, green: CGFloat(rgb.green) / 255, blue: CGFloat(rgb.blue) / 255, alpha: 1)
    }
}

extension CandidateView.Icon {
    func lightTone(dark: Bool) -> IconTone { (tone ?? Self.token(of: color)).tone(dark: dark) }

    private static func token(of color: NSColor) -> IconToken.Color {
        if let name = IconToken.Color.names.first(where: { IconToken.Color.named($0).map(NSColor.icon) == color }) {
            return IconToken.Color.named(name) ?? .gray
        }
        guard let rgb = color.usingColorSpace(.sRGB) else { return .gray }
        func byte(_ part: CGFloat) -> UInt8 { UInt8((min(max(part, 0), 1) * 255).rounded()) }
        return .rgb(red: byte(rgb.redComponent), green: byte(rgb.greenComponent), blue: byte(rgb.blueComponent))
    }
}
