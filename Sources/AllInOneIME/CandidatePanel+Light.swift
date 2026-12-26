import AllInOneIMECore
import AllInOneIMEMac
import AppKit

extension CandidateView {
    static func inputLine(_ text: String) -> NSAttributedString { inputLine(text, drawsCaret: true) }

    static func inputLine(_ text: String, drawsCaret: Bool) -> NSAttributedString {
        let line = NSMutableAttributedString(string: text, attributes: [.font: Fonts.input, .foregroundColor: NSColor.labelColor])
        let caret = (text as NSString).range(of: PanelModel.caretMark)
        guard caret.location != NSNotFound else { return line }
        var room = Metrics.caretRoom
        if caret.location > 0 {
            let lead = caretLead(in: text), letter = (text as NSString).rangeOfComposedCharacterSequence(at: caret.location - 1)
            line.addAttribute(.kern, value: lead, range: letter)
            room -= lead
        }
        line.addAttributes([.foregroundColor: drawsCaret ? caretInk : .clear, .kern: room - width(PanelModel.caretMark, Fonts.input)], range: caret)
        return line
    }

    private static func caretLead(in line: String) -> CGFloat {
        (Metrics.caretRoom - Metrics.caretWidth) * (line.hasSuffix(PanelModel.caretMark) ? 1 : 0.5)
    }

    static let caretInk = NSColor(name: "AllInOneIMEPanelCaret") { appearance in
        NSColor(PanelLight.caret(dark: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua))
    }

    func inputString() -> NSAttributedString? { model.inputLine.map { Self.inputLine($0, drawsCaret: !showsLight) } }

    var lightView: PanelLightView? { subviews.lazy.compactMap { $0 as? PanelLightView }.first }

    var showsLight: Bool { lightView?.isHidden == false }

    func lightShown(_ shown: Bool) {
        guard shown, caretFrame != nil else {
            if showsLight { needsDisplay = true }
            lightView?.removeFromSuperview()
            return
        }
        let light = lightView ?? addLight(), lit = Self.seesThrough
        guard light.isHidden == lit else { return }
        light.isHidden = !lit
        if lit { placeLight() } else { light.still() }
        needsDisplay = true
    }

    private func addLight() -> PanelLightView {
        let light = PanelLightView(frame: .zero)
        light.isHidden = true
        light.displayOptionsChanged = { [weak self] in
            self?.lightShown(true)
            self?.placeLight()
        }
        addSubview(light)
        return light
    }

    func placeLight() {
        guard showsLight, let light = lightView else { return }
        guard let caret = caretFrame, let area = lightArea else { return lightShown(false) }
        let place = PanelLightView.Place(caret: caret.offsetBy(dx: -area.minX, dy: -area.minY), reach: lightReach,
                                         ground: isDark ? .dark : .light, ruled: chatLook == nil)
        light.show(place, in: area, typed: model.inputLine ?? "", moves: !Self.reducesMotion)
    }

    private var lightReach: PanelLight.Reach {
        PanelLight.reach(waiting: model.isWaiting, picking: model.isPicking, after: model.afterCaret)
    }

    private var lightArea: NSRect? {
        guard let inputFrame else { return nil }
        guard chatLook == nil else {
            return NSRect(x: Metrics.padding, y: inputFrame.minY - Metrics.chatFieldInsetY, width: contentSize.width - 2 * Metrics.padding,
                          height: inputFrame.height + 2 * Metrics.chatFieldInsetY)
        }
        let top = inputFrame.minY - Metrics.inputInsetY
        return NSRect(x: 0, y: top, width: contentSize.width, height: (topRuleY ?? inputFrame.maxY + Metrics.inputInsetY) - top)
    }

    var caretFrame: NSRect? {
        guard let inputFrame, let line = model.inputLine else { return nil }
        let mark = (line as NSString).range(of: PanelModel.caretMark)
        guard mark.location != NSNotFound else { return nil }
        return Self.laidOut(Self.inputLine(line)) { layout, _ in
            let glyph = layout.glyphIndexForCharacter(at: mark.location)
            let fragment = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil), start = layout.location(forGlyphAt: glyph)
            let middle = fragment.minY + start.y - Fonts.input.capHeight / 2
            let lead = mark.location > 0 ? 0 : (Metrics.caretRoom - Metrics.caretWidth) / 2
            return NSRect(x: inputFrame.minX + fragment.minX + start.x + lead, y: inputFrame.minY + middle - Metrics.caretHeight / 2,
                          width: Metrics.caretWidth, height: Metrics.caretHeight)
        }
    }

    static func drawEdge(in bounds: NSRect, dark: Bool) {
        let width: CGFloat = 0.75, radius = Metrics.cornerRadius
        let ring = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        ring.append(NSBezierPath(roundedRect: bounds.insetBy(dx: width, dy: width), xRadius: radius - width, yRadius: radius - width))
        ring.windingRule = .evenOdd
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        ring.addClip()
        let shares: [CGFloat] = dark ? [0.34, 0.09, 0.05, 0.15] : [0.06, 0.1, 0.12, 0.16]
        NSGradient(colors: shares.map { NSColor(white: dark ? 1 : 0, alpha: $0) })?.draw(in: bounds, angle: 70)
    }
}

extension PanelModel {
    static let caretMark = "▏"

    var isPicking: Bool {
        horizontal || candidates != nil || showsWords
    }

    private var showsWords: Bool {
        !showsSettings && rows.contains { $0.kind == .candidate && $0.icon == nil && $0.comment.isEmpty }
    }

    var hint: String? {
        guard !isWaiting, input?.text.isEmpty == true, let placeholder = chat?.placeholder, !placeholder.isEmpty else { return nil }
        return placeholder
    }

    var afterCaret: PanelLight.AfterCaret {
        guard hint == nil else { return .hint }
        guard let input, let caret = input.caret, caret < input.text.count else { return .nothing }
        return .text
    }
}

extension CandidateView.Fonts {
    static let input = NSFont.systemFont(ofSize: 19)
}

extension CandidateView.Metrics {
    static let inputInsetY: CGFloat = 10
    static let chatFieldInsetY: CGFloat = 6
    static let caretWidth: CGFloat = 2
    static let caretRoom: CGFloat = 3.5
    static let caretHeight: CGFloat = 22
}
