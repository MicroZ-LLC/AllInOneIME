import AllInOneIMECore
import AppKit

extension CandidateView {
    enum SettingsButtonMetrics {
        static let iconSide: CGFloat = Metrics.smallKeycapHeight - 1
        static let hitSide: CGFloat = 24
        static let gap: CGFloat = 8
    }

    var showsSettingsButton: Bool { model.showsSettings && model.chat == nil }

    var showsFooter: Bool { keptFooter == true || hasFooterContent }

    var hasFooterContent: Bool {
        showsSettingsButton || !model.footer.isEmpty || !model.hints.isEmpty || model.note != nil || model.detail != nil
    }

    var settingsReserve: CGFloat {
        showsSettingsButton ? (SettingsButtonMetrics.iconSide + SettingsButtonMetrics.hitSide) / 2 + SettingsButtonMetrics.gap : 0
    }

    var settingsIconFrame: NSRect? {
        guard showsSettingsButton else { return nil }
        let side = SettingsButtonMetrics.iconSide
        let midY = footerY + 1 + Metrics.footerGap + Metrics.smallKeycapHeight / 2
        return NSRect(x: contentSize.width - Metrics.padding - Metrics.rowInsetX - side, y: (midY - side / 2).rounded(),
                      width: side, height: side)
    }

    var settingsFrame: NSRect? {
        let outset = (SettingsButtonMetrics.iconSide - SettingsButtonMetrics.hitSide) / 2
        return settingsIconFrame?.insetBy(dx: outset, dy: outset)
    }

    func isOnSettings(_ point: NSPoint) -> Bool { openSettingsFrame?.contains(point) ?? false }

    func settingsMouseDown(_ event: NSEvent) -> Bool {
        guard keptFooter == nil, isOnSettings(convert(event.locationInWindow, from: nil)) else { return false }
        ringView?.press()
        pointer.settingsClicked()
        return true
    }

    var settingsButton: (frame: NSRect, press: @MainActor @Sendable () -> Void)? {
        keptFooter != nil ? nil : settingsFrame.map { ($0, { @MainActor [weak self] in self?.pointer.settingsClicked() }) }
    }

    static var settingsSpoken: String?

    func settingsNamed(_ children: [Any]) -> [Any] {
        guard let spoken = Self.settingsSpoken, settingsButton != nil, let button = children.last as? NSAccessibilityElement else { return children }
        button.setAccessibilityLabel(spoken)
        return children
    }

    func drawSettingsButton(dark: Bool) {
        guard !showsRing, let frame = settingsFrame, let icon = settingsIconFrame else { return }
        if hoveredSettings {
            NSColor.labelColor.withAlphaComponent(dark ? 0.1 : 0.07).setFill()
            NSBezierPath(roundedRect: frame.insetBy(dx: 1, dy: 1), xRadius: Metrics.keycapRadius, yRadius: Metrics.keycapRadius).fill()
        }
        guard let ink = palette.footerColor.usingColorSpace(.sRGB),
              let image = Self.symbol("gearshape", pointSize: 13, color: ink.withAlphaComponent(1), dark: dark) else { return }
        let size = image.size
        let scale = min(icon.width / size.width, icon.height / size.height)
        let fitted = NSSize(width: size.width * scale, height: size.height * scale)
        image.draw(in: NSRect(x: icon.midX - fitted.width / 2, y: icon.midY - fitted.height / 2, width: fitted.width, height: fitted.height),
                   from: .zero, operation: .sourceOver, fraction: ink.alphaComponent, respectFlipped: true, hints: nil)
    }

    func updateSettingsToolTip() {
        guard model.chat == nil else {
            settingsToolTip = nil
            return
        }
        let frame = keptFooter == nil ? settingsFrame : nil
        if frame != nil { window?.allowsToolTipsWhenApplicationIsInactive = true }
        guard frame != settingsToolTip?.frame else { return }
        if let old = settingsToolTip { removeToolTip(old.tag) }
        settingsToolTip = frame.map { (addToolTip($0, owner: self, userData: nil), $0) }
    }
}

extension CandidateView: NSViewToolTipOwner {
    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        isOnSettings(point) ? PanelAccessibility.settingsLabel : model.chat?.continueButton?.hint ?? ""
    }
}
