import AllInOneIMECore
import AppKit

extension CandidateView {
    enum ContinueMetrics {
        static let insetX: CGFloat = 7
        static let height: CGFloat = 18
        static let gap: CGFloat = 16
    }

    func continueLabel(_ button: PanelModel.Chat.ContinueButton, ink: NSColor = .white) -> NSAttributedString {
        NSAttributedString(string: button.label, attributes: [.font: Fonts.pillLabel, .foregroundColor: ink])
    }

    static func continueColors() -> (fill: NSColor, ink: NSColor) {
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        let fill = accent.blended(withFraction: 0.15, of: .black) ?? accent, dark = NSColor(white: 0.1, alpha: 1)
        return (fill, NSColor.white.contrastRatio(over: fill) >= dark.contrastRatio(over: fill) ? .white : dark)
    }

    func chatHeaderSpacer(_ chat: PanelModel.Chat) -> NSAttributedString? {
        guard let button = chat.continueButton else { return nil }
        let width = ceil(continueLabel(button).size().width) + 2 * ContinueMetrics.insetX + ContinueMetrics.gap
        return NSAttributedString(string: "\u{00A0}\u{00A0}", attributes: [.font: Fonts.comment, .kern: width])
    }

    func continueFrame(width: CGFloat? = nil) -> NSRect? {
        guard let button = model.chat?.continueButton, let header = headerFrame else { return nil }
        let size = continueLabel(button).size()
        let line = ceil(Fonts.action.ascender - Fonts.action.descender + Fonts.action.leading)
        let buttonWidth = ceil(size.width) + 2 * ContinueMetrics.insetX
        let right = (width ?? contentSize.width) - Metrics.padding - Metrics.rowInsetX + ContinueMetrics.insetX
        return NSRect(x: right - buttonWidth, y: (header.minY + line / 2 - ContinueMetrics.height / 2).rounded(), width: buttonWidth,
                      height: ContinueMetrics.height)
    }

    func drawContinueButton(dark: Bool) {
        guard let button = model.chat?.continueButton, let frame = continueFrame() else { return }
        let colors = Self.continueColors()
        colors.fill.setFill()
        NSBezierPath(roundedRect: frame, xRadius: frame.height / 2, yRadius: frame.height / 2).fill()
        let text = continueLabel(button, ink: colors.ink), size = text.size()
        text.draw(at: NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
    }

    func continueMouse(_ event: NSEvent?) -> Bool {
        guard let event, event.type == .leftMouseDown, !event.modifierFlags.contains(.control),
              let frame = continueFrame(), frame.contains(convert(event.locationInWindow, from: nil)) else { return false }
        pointer.handoffClicked(0)
        return true
    }

    func updateContinueToolTip(width: CGFloat) {
        removeAllToolTips()
        guard let frame = continueFrame(width: width) else { return }
        window?.allowsToolTipsWhenApplicationIsInactive = true
        addToolTip(frame, owner: self, userData: nil)
    }

}

extension CandidateView: PanelAccessibilityButton {
    var accessibilityButton: (frame: NSRect, press: @MainActor @Sendable () -> Void)? {
        continueFrame().map { frame in (frame, { @MainActor [weak self] in self?.pointer.handoffClicked(0) }) }
    }
}

extension CandidateView: NSViewToolTipOwner {
    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        model.chat?.continueButton?.hint ?? ""
    }
}
