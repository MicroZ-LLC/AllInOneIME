import AllInOneIMECore
import AppKit

/// A conversation's button at its title's right end (`PanelModel.Chat.continueButton`, owner 2026-12-15): "↗ 在 Claude 中
/// 继续", a solid pill of the accent color (0.7.8: blue on a light blue wash read poorly over a white page). A click goes
/// on where ⌘⏎'s first would (`SessionEvent.handoff(0)`); its tooltip names that place in full and ⌘⏎. Drawn by the panel's view as everything else on it, never a control: the panel is never key, and the
/// button takes no keys (rule 1: they do what they did). VoiceOver has it as a button it can press (`PanelAccessibility`).
/// Kept out of CandidatePanel.swift, which is over the size limit and which the panel's tests compile on their own.
extension CandidateView {
    enum ContinueMetrics {
        static let insetX: CGFloat = 7
        static let height: CGFloat = 18
        /// Between the title and the button, at the least (`chatHeaderSpacer`).
        static let gap: CGFloat = 16
    }

    /// What the button says, in `ink` (`continueColors`; as wide in any color).
    func continueLabel(_ button: PanelModel.Chat.ContinueButton, ink: NSColor = .white) -> NSAttributedString {
        NSAttributedString(string: button.label, attributes: [.font: Fonts.pillLabel, .foregroundColor: ink])
    }

    /// The button's fill, the accent a little darkened, and its words: white, or near black on a light accent (yellow,
    /// orange), whichever reads better on it, for every accent the system offers.
    static func continueColors() -> (fill: NSColor, ink: NSColor) {
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        let fill = accent.blended(withFraction: 0.15, of: .black) ?? accent, dark = NSColor(white: 0.1, alpha: 1)
        return (fill, NSColor.white.contrastRatio(over: fill) >= dark.contrastRatio(over: fill) ? .white : dark)
    }

    /// Room on the title's line for the button (an invisible run as wide as it): the panel is as wide as both need.
    func chatHeaderSpacer(_ chat: PanelModel.Chat) -> NSAttributedString? {
        guard let button = chat.continueButton else { return nil }
        let width = ceil(continueLabel(button).size().width) + 2 * ContinueMetrics.insetX + ContinueMetrics.gap
        return NSAttributedString(string: "\u{00A0}\u{00A0}", attributes: [.font: Fonts.comment, .kern: width])
    }

    /// Where the button is: on the title's line, at the right end of a panel `width` wide (nil: as wide as it is now).
    /// Nil: no button, or no title.
    func continueFrame(width: CGFloat? = nil) -> NSRect? {
        guard let button = model.chat?.continueButton, let header = headerFrame else { return nil }
        let size = continueLabel(button).size()
        let line = ceil(Fonts.action.ascender - Fonts.action.descender + Fonts.action.leading)
        let buttonWidth = ceil(size.width) + 2 * ContinueMetrics.insetX
        let right = (width ?? contentSize.width) - Metrics.padding - Metrics.rowInsetX + ContinueMetrics.insetX
        return NSRect(x: right - buttonWidth, y: (header.minY + line / 2 - ContinueMetrics.height / 2).rounded(), width: buttonWidth,
                      height: ContinueMetrics.height)
    }

    /// Over the header (`drawChatMarks`): the button, a solid pill (`continueColors`), so that its words read on any
    /// page behind the glass, in the light and the dark alike.
    func drawContinueButton(dark: Bool) {
        guard let button = model.chat?.continueButton, let frame = continueFrame() else { return }
        let colors = Self.continueColors()
        colors.fill.setFill()
        NSBezierPath(roundedRect: frame, xRadius: frame.height / 2, yRadius: frame.height / 2).fill()
        let text = continueLabel(button, ink: colors.ink), size = text.size()
        text.draw(at: NSPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
    }

    /// A press on the button: gone on (`PanelPointer.handoffClicked(0)`), and the press is the button's. Others: not.
    func continueMouse(_ event: NSEvent?) -> Bool {
        guard let event, event.type == .leftMouseDown, !event.modifierFlags.contains(.control),
              let frame = continueFrame(), frame.contains(convert(event.locationInWindow, from: nil)) else { return false }
        pointer.handoffClicked(0)
        return true
    }

    /// The button's tooltip where it is now, the panel `width` wide (`fitChat`): shown though the input method is never
    /// the active app.
    func updateContinueToolTip(width: CGFloat) {
        removeAllToolTips()
        guard let frame = continueFrame(width: width) else { return }
        window?.allowsToolTipsWhenApplicationIsInactive = true
        addToolTip(frame, owner: self, userData: nil)
    }

}

extension CandidateView: PanelAccessibilityButton {
    /// The button for VoiceOver (`PanelAccessibility.children`): where it is, and what a press does.
    var accessibilityButton: (frame: NSRect, press: @MainActor @Sendable () -> Void)? {
        continueFrame().map { frame in (frame, { @MainActor [weak self] in self?.pointer.handoffClicked(0) }) }
    }
}

extension CandidateView: NSViewToolTipOwner {
    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        model.chat?.continueButton?.hint ?? ""
    }
}
