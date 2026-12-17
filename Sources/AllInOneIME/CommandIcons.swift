import AllInOneIMECore
import AppKit
import os
import QuartzCore

/// The icons of the command list, like the colored squares of iOS Settings, as the Mac draws them: the core's tokens
/// (`IconToken`: one for each built-in command, one for each kind of custom command, a plugin's own or a puzzle piece,
/// a script extension's own emoji, image or symbol, an app's, a folder's or a file's own icon as Finder shows it, each
/// with the built-in one it falls back to), and the settings window's sections.
enum CommandIcons {
    static func icon(for command: Command) -> CandidateView.Icon { CandidateView.Icon(IconToken.command(command)) }

    /// A plugin's own icon, or a puzzle piece (a chain link for a link plugin).
    static func icon(for plugin: InstalledPlugin) -> CandidateView.Icon { CandidateView.Icon(IconToken.plugin(plugin)) }

    /// A script extension's icon: its emoji, its image file, or its SF Symbol; else one for what it does, in
    /// teal (Raycast's red for a Raycast script).
    static func icon(for script: ScriptCommand) -> CandidateView.Icon { CandidateView.Icon(IconToken.script(script)) }

    static let scripts = CandidateView.Icon(symbol: "terminal.fill", color: .systemTeal)

    /// An extension's image file, read again only when its modification date changes (the list is drawn on each
    /// key: a stat then, not a read).
    private static var images: [String: (date: Date?, image: NSImage?)] = [:]

    static func image(_ path: String) -> NSImage? {
        let date = FileDate.own(path)
        if let known = images[path], known.date == date { return known.image }
        let image = date == nil ? nil : NSImage(contentsOfFile: path)
        images[path] = (date, image)
        return image
    }

    /// A custom command's own icon, or one for its type.
    static func icon(for custom: CustomCommand) -> CandidateView.Icon { CandidateView.Icon(IconToken.custom(custom)) }

    /// The settings window's sections, like System Settings: a colored square with a symbol.
    static let input = CandidateView.Icon(symbol: "keyboard.fill", color: .systemGray)
    static let translate = CandidateView.Icon(symbol: "translate", color: .systemBlue)
    /// The Commands page's: ⌘, as a command without an icon of its own has it (`IconToken.Builtin.command`), never "@":
    /// the magic key that opens the commands is the user's choice.
    static let commands = CandidateView.Icon(symbol: "command", color: .systemIndigo)
    static let plugins = CandidateView.Icon(symbol: "puzzlepiece.extension.fill", color: .systemPink)
    static let provider = CandidateView.Icon(symbol: "cpu.fill", color: .systemTeal)
    /// Settings → Agent: `@agent`'s own.
    static var agent: CandidateView.Icon { icon(for: .agent) }
    static let advanced = CandidateView.Icon(symbol: "gearshape.2.fill", color: .systemGray)

    /// A background task's state in `@tasks`.
    static func icon(for progress: AgentSession.Progress) -> CandidateView.Icon { CandidateView.Icon(IconToken.progress(progress)) }

    /// "blue", "systemBlue" or "#34C759"; nil for anything else (`IconToken.Color.named`).
    static func color(_ name: String?) -> NSColor? { IconToken.Color.named(name).map(NSColor.icon) }
}

extension CandidateView.Icon {
    /// `token` as the Mac draws it: a built-in icon as its SF Symbol; a symbol the Mac doesn't have (one a custom command,
    /// a plugin or a script extension named) as the token's fallback; an emoji instead of the square; an image file, or
    /// the fallback when it can't be read; an app's, a folder's or a file's own icon (`CandidateView.itemIcon`), the
    /// fallback until it is in.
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
    }
}

// MARK: - Symbols as the panel draws them

extension CandidateView {
    private struct SymbolKey: Hashable {
        var name: String
        var pointSize: CGFloat
        var color: NSColor
        var dark: Bool
        var inked: Bool
    }
    private static var symbols: [SymbolKey: NSImage] = [:]

    /// An SF Symbol in `color` (`inked`: a little darker on light, lighter on dark, as on an icon's tinted square), made
    /// once for each appearance: drawn with each key, it isn't looked up and colored again. Nil: no such symbol.
    static func symbol(_ name: String, pointSize: CGFloat, color: NSColor, dark: Bool, inked: Bool = false) -> NSImage? {
        let key = SymbolKey(name: name, pointSize: pointSize, color: color, dark: dark, inked: inked)
        if let image = symbols[key] { return image }
        var ink = color
        if inked, let rgb = color.usingColorSpace(.sRGB) {
            ink = (dark ? rgb.blended(withFraction: 0.15, of: .white) : rgb.blended(withFraction: 0.22, of: .black)) ?? rgb
        }
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [ink]))
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) else {
            return nil
        }
        if symbols.count > 200 { symbols.removeAll(keepingCapacity: true) }
        symbols[key] = image
        return image
    }
}

// MARK: - The status line, and voice input's mark on it

extension CandidateView {
    /// The status line as drawn: its text, after room for voice input's mark if it has one (`PanelModel.statusIcon`).
    func statusString() -> NSAttributedString? {
        Self.status(plainStatusString(), icon: model.statusIcon, scale: window?.backingScaleFactor ?? 2)
    }

    private func plainStatusString() -> NSAttributedString? {
        switch model.status {
        case .none:
            return nil
        case let .loading(text):
            // Rows held for what is coming say it already (and the footer who writes them).
            guard model.pending == 0 || model.transcript else { return nil }
            return NSAttributedString(string: text, attributes: [
                .font: Fonts.status, .foregroundColor: NSColor.secondaryLabelColor,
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

    /// The status line's `text` after voice input's mark (`PanelModel.statusIcon`): room for its bars, which a view of
    /// their own draws (`placeVoiceBars`), as tall as the text looks (`VoiceBars.height`), on the middle of its capitals
    /// (`VoiceBars.middle`), `VoiceBars.gap` before it. The room fits in the text's line, which is as tall as without it.
    /// No mark: `text`.
    static func status(_ text: NSAttributedString?, icon: PanelModel.StatusIcon?, scale: CGFloat) -> NSAttributedString? {
        guard let text, icon != nil else { return text }
        let font = Fonts.status, height = VoiceBars.height(font)
        let room = NSSize(width: VoiceBars.width(height: height, scale: scale) + VoiceBars.gap, height: height)
        let attachment = NSTextAttachment()
        attachment.image = NSImage(size: room, flipped: false) { _ in true }  // nothing (no image: a placeholder's)
        attachment.bounds = NSRect(origin: NSPoint(x: 0, y: VoiceBars.middle(font) - height / 2), size: room)
        let line = NSMutableAttributedString(attachment: attachment)
        line.addAttribute(.font, value: font, range: NSRange(location: 0, length: line.length))
        line.append(text)
        return line
    }

    /// Voice input's bars (`VoiceBarsView`) over the room the status line, laid out in `frame`, leaves them (`status`):
    /// their middle on the middle of the text's capitals, from its first line's baseline. None without the mark.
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

    /// The bars move only while the panel shows (`CandidatePanel.show`, `hide`).
    func voiceBarsShown(_ shown: Bool) { voiceBars?.shown = shown }

    private var voiceBars: VoiceBarsView? { subviews.lazy.compactMap { $0 as? VoiceBarsView }.first }

    /// Where the first line of `text` has its baseline, from its top, as `draw(with:options:)` lays it out: at its first
    /// glyph after the mark's room (an attachment's place is its bottom, not the baseline).
    private static func firstBaseline(_ text: NSAttributedString) -> CGFloat {
        laidOut(text) { layout, _ in
            let glyph = min(1, layout.numberOfGlyphs - 1)
            guard glyph >= 0 else { return 0 }
            return layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY + layout.location(forGlyphAt: glyph).y
        }
    }
}

// MARK: - The line of input, and a click on it (kept here: CandidatePanel.swift is over the size limit)

extension CandidateView {
    /// The line of input as drawn (`inputString`) and measured for a click on it (`boundary(in:at:)`): its caret ("▏")
    /// in the accent color, as the Mac draws a text's insertion point, light or dark, and as narrow as its stroke, 3 points
    /// with a little room after it (the glyph's box is a block's: the letters after a caret inside the pinyin would stand
    /// apart).
    static func inputLine(_ text: String) -> NSAttributedString {
        let line = NSMutableAttributedString(string: text, attributes: [.font: Fonts.candidate, .foregroundColor: NSColor.labelColor])
        let caret = (text as NSString).range(of: "▏")
        if caret.location != NSNotFound { line.addAttributes([.foregroundColor: NSColor.controlAccentColor, .kern: 3 - width("▏", Fonts.candidate)], range: caret) }
        return line
    }

    /// `text` laid out as the panel draws it (`draw(with:options:)` in a box `Metrics.maxTextWidth` wide, from the top:
    /// a longer line wraps), for `body` to read.
    static func laidOut<T>(_ text: NSAttributedString, _ body: (NSLayoutManager, NSTextContainer) -> T) -> T {
        let storage = NSTextStorage(attributedString: text), layout = NSLayoutManager()
        let container = NSTextContainer(size: NSSize(width: Metrics.maxTextWidth, height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        return withExtendedLifetime(storage) { body(layout, container) }
    }

    /// The boundary between `input`'s characters nearest `point` (from the top left of the line's frame): the line laid
    /// out as drawn (`inputLine`, `laidOut`: on as many lines as it wraps onto), the glyph under the point or nearest it
    /// on the line clicked, and the side of it the point is on (`PanelModel.Input.boundary(atDrawn:)`).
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

// MARK: - Text cut to fit, and rows on their way (kept here: CandidatePanel.swift is over the size limit)

extension CandidateView {
    /// `text` on one line no wider than `width`: as it is, or its longest start that fits with "…" after it (whole
    /// characters, so an emoji or a Hangul syllable isn't split).
    static func fitted(_ text: NSAttributedString, width: CGFloat) -> NSAttributedString {
        guard text.length > 0, ceil(text.size().width) > width else { return text }
        let string = text.string as NSString
        var ends: [Int] = [0]  // where each character ends, in UTF-16
        string.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: .byComposedCharacterSequences) {
            _, range, _, _ in ends.append(range.upperBound)
        }
        func cut(_ end: Int) -> NSAttributedString {
            // Not "word …": the space before the "…" goes.
            var end = end
            while end > 0, let scalar = Unicode.Scalar(string.character(at: end - 1)), CharacterSet.whitespaces.contains(scalar) { end -= 1 }
            let out = NSMutableAttributedString(attributedString: text.attributedSubstring(from: NSRange(location: 0, length: end)))
            out.append(NSAttributedString(string: "…", attributes: text.attributes(at: max(end - 1, 0), effectiveRange: nil)))
            return out
        }
        // The most characters that fit with the "…" (none at least).
        var low = 0, high = ends.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if ceil(cut(ends[mid]).size().width) <= width { low = mid } else { high = mid - 1 }
        }
        return cut(ends[low])
    }
}

/// A light passing over the bars of rows on their way (`PanelModel.pending`), left to right, again and again: Core
/// Animation's, so the main thread (the keys) isn't asked for it. Drawn over the bars, which the panel draws; nothing to
/// click (clicks go to the panel), and nothing in an offscreen image.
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

    /// The bars, in its own coordinates from its top left, and the light's color for the appearance.
    func update(bars: [NSRect], dark: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.frame = bounds
        let light = NSColor.white.withAlphaComponent(dark ? 0.1 : 0.55).cgColor, clear = NSColor.white.withAlphaComponent(0).cgColor
        gradient.colors = [clear, light, clear]
        let path = CGMutablePath()
        let flipped = gradient.contentsAreFlipped()
        for bar in bars {
            // Unless the layers are flipped, their y goes up: the bar's from the bottom.
            let rect = CGRect(x: bar.minX, y: flipped ? bar.minY : bounds.height - bar.maxY, width: bar.width, height: bar.height)
            path.addRoundedRect(in: rect, cornerWidth: bar.height / 2, cornerHeight: bar.height / 2)
        }
        mask.path = path
        CATransaction.commit()
    }
}

/// Voice input's mark (`PanelModel.StatusIcon`), sound bars: five bars with fully round ends, as drawn on a 24 × 24 box
/// (each one's left edge and full height there, all as wide and centered on y = 12), scaled to the status's text.
enum VoiceBars {
    static let lefts: [CGFloat] = [2.6, 6.7, 10.7, 14.7, 18.8]
    static let heights: [CGFloat] = [6, 13, 19, 11, 5]
    static let tallest: CGFloat = 19
    static let barWidth: CGFloat = 2.6
    /// Listening, each bar goes from 45 % of its height to all of it and back, eased, in 1.1 s, each 0.15 s after the one
    /// before it. Recognizing, they stay at 45 %.
    static let period = 1.1, stagger = 0.15
    static let low: CGFloat = 0.45
    /// Following the microphone's loudness (`VoiceLevel`): from 30 % of their height (silence) to all of it.
    static let quiet: CGFloat = 0.3
    /// From the bars to the status's text: about 6 points to its first stroke.
    static let gap: CGFloat = 5.5

    /// How tall the mark is in a line of `font` (its tallest bar at full height): a point more than the text's size (14
    /// points at 13), as big as its Chinese characters look, but no taller than the line has room for around the bars'
    /// middle, so that the line is as tall as without it.
    static func height(_ font: NSFont) -> CGFloat {
        let center = middle(font)
        return min(font.pointSize + 1, 2 * min(font.ascender - center, center - font.descender))
    }

    /// Where the bars' middle is, above the text's baseline: on the middle of its capitals, where Chinese characters and
    /// English capitals have theirs (the middle of its x-height looked low).
    static func middle(_ font: NSFont) -> CGFloat { font.capHeight / 2 }

    /// Each bar's height, a share of its full height. Listening, `time` seconds in: following `level` (0…1) where one came
    /// in, with a little of the rhythm so they look alive, else the rhythm; still at full height with Reduce Motion
    /// (`reduceMotion`). Recognizing (not `listening`): still and low.
    static func shares(listening: Bool, time: Double, level: Double? = nil, reduceMotion: Bool = false) -> [CGFloat] {
        guard listening else { return heights.map { _ in low } }
        guard !reduceMotion else { return heights.map { _ in 1 } }
        return heights.indices.map { index in
            // 0 … 1 … 0, slow at either end (eased in and out), each bar after the one before it.
            let wave = CGFloat(1 - cos(2 * .pi * (time - stagger * Double(index)) / period)) / 2
            guard let level else { return low + (1 - low) * wave }
            return quiet + (1 - quiet) * CGFloat(min(max(level, 0), 1)) * (0.8 + 0.2 * wave)
        }
    }

    /// How wide a bar is and how far from one bar's left edge to the next's, in whole pixels at `scale` (pixels a point;
    /// at 1× as at 2×, so the mark is as wide on either), for a mark `height` points tall: the box's evenly spaced bars,
    /// every straight edge sharp. At 2× and 13-point text: 4 pixels wide, 2 apart (at 1×, 2 and 1: sharp there too).
    private static func columns(height: CGFloat, scale: CGFloat) -> (width: CGFloat, pitch: CGFloat, scale: CGFloat) {
        let scale = max(scale, 2), unit = height / tallest * scale
        let pitch = max(2, ((lefts[lefts.count - 1] - lefts[0]) / CGFloat(lefts.count - 1) * unit).rounded())
        return (min(pitch - 1, max(1, (barWidth * unit).rounded())), pitch, scale)
    }

    /// How wide the mark is, in points.
    static func width(height: CGFloat, scale: CGFloat) -> CGFloat {
        let columns = columns(height: height, scale: scale)
        return (columns.pitch * CGFloat(heights.count - 1) + columns.width) / columns.scale
    }

    /// The bars at `shares` of their full heights, the first at x = 0, all centered on `midY` (on the pixel line nearest
    /// it), the tallest `height` points at full height; their sides on whole pixels at `scale`.
    static func rects(_ shares: [CGFloat], midY: CGFloat, height: CGFloat, scale: CGFloat) -> [CGRect] {
        let (width, pitch, scale) = columns(height: height, scale: scale), mid = (midY * scale).rounded() / scale
        return zip(heights, shares).enumerated().map { index, bar in
            let barHeight = bar.0 / tallest * height * bar.1
            return CGRect(x: CGFloat(index) * pitch / scale, y: mid - barHeight / 2, width: width / scale, height: barHeight)
        }
    }
}

/// Voice input's mark on the status line, in the room its text leaves it (`CandidateView.placeVoiceBars`): red bars
/// moving while it listens, following the microphone's loudness where it comes in (`VoiceLevel`); gray, low and still
/// while it recognizes; still at full height with Reduce Motion. A small view of its own, drawn again with the display
/// (30 times a second at most) only while it listens and the panel shows: nothing else of the panel is drawn for it, and
/// the main thread is asked for five rounded rectangles a frame, so no key waits on it.
final class VoiceBarsView: NSView {
    /// What it shows; nil: nothing (no voice input now).
    var icon: PanelModel.StatusIcon? {
        didSet {
            guard icon != oldValue else { return }
            if icon == .listening { startedAt = CACurrentMediaTime() }
            update()
        }
    }
    /// Whether the panel shows (`CandidateView.voiceBarsShown`): it moves only then.
    var shown = false {
        didSet { if shown != oldValue { update() } }
    }
    /// The bars' middle, from its top, and how tall the tallest is at full height (`VoiceBars.rects`).
    var midY: CGFloat = 0
    var markHeight: CGFloat = 0
    /// When it started listening: where the rhythm starts.
    var startedAt = CACurrentMediaTime()
    private var link: CADisplayLink?

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        update()
    }

    /// Drawn again; moving (the display link on) only while it listens, shown, in a window, with motion on.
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
        // Out of its window, or Reduce Motion turned on meanwhile: still from now on.
        if window == nil || CandidateView.reducesMotion { update() } else { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let icon else { return }
        let listening = icon == .listening
        let shares = VoiceBars.shares(listening: listening, time: CACurrentMediaTime() - startedAt,
                                      level: listening ? VoiceLevel.current : nil, reduceMotion: CandidateView.reducesMotion)
        // The pixels it is drawn in: the window's, or an image's.
        let scale = NSGraphicsContext.current.map { abs($0.cgContext.userSpaceToDeviceSpaceTransform.a) } ?? 2
        (listening ? NSColor.systemRed : .secondaryLabelColor).setFill()
        for bar in VoiceBars.rects(shares, midY: midY, height: markHeight, scale: scale) {
            let radius = min(bar.width, bar.height) / 2
            NSBezierPath(roundedRect: bar, xRadius: radius, yRadius: radius).fill()
        }
    }
}

/// The microphone's loudness while voice input records, for its bars to follow (`VoiceBarsView`): 0…1, smoothed, as
/// `DictationSession` measures each buffer on its way to the recognizer, on the audio's thread; the main thread only
/// reads it as the bars are drawn. Only the latest, in memory: never kept, never sent. Nil: none in the last moment (no
/// recording, or audio it can't read): the bars keep their own rhythm.
enum VoiceLevel {
    private static let latest = OSAllocatedUnfairLock<(level: Double, at: CFTimeInterval)?>(initialState: nil)

    static var current: Double? {
        guard let latest = latest.withLock({ $0 }), CACurrentMediaTime() - latest.at < 0.3 else { return nil }
        return latest.level
    }

    /// The latest level; nil: none (a recording starts or ends).
    static func heard(_ level: Double?) {
        let now = CACurrentMediaTime()
        latest.withLock { $0 = level.map { ($0, now) } }
    }
}

extension NSColor {
    /// An icon's color: the system's colors (they follow the appearance), a gray, or an exact sRGB one.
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
