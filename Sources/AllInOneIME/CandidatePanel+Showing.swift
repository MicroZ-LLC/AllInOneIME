import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import os
import QuartzCore

extension CandidatePanel {
    static func glass(around view: NSView) -> NSView {
        view.autoresizingMask = [.width, .height]
        if #available(macOS 26.0, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = CandidateView.Metrics.cornerRadius
            glass.contentView = view
            return glass
        }
        let effect = NSVisualEffectView()
        effect.material = .menu
        effect.blendingMode = .behindWindow
        effect.state = .active
        let radius = CandidateView.Metrics.cornerRadius
        let mask = NSImage(size: NSSize(width: radius * 2 + 1, height: radius * 2 + 1), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        mask.resizingMode = .stretch
        effect.maskImage = mask
        effect.addSubview(view)
        return effect
    }

    func show(_ model: PanelModel, anchor: NSRect) {
        let appearing = !isShowing
        if appearing { Self.publishKeys?(true) }
        pendingHide?.cancel()
        pendingHide = nil
        view.screenHeight = Self.screen(for: anchor)?.visibleFrame.height
        let opensBeside = keepCommandPanel(model, anchor: anchor, appearing: appearing)
        view.minimumWidth = keptWidth(for: model, appearing: appearing)
        fill(with: model, at: anchor)
        view.motionShown(true)
        let (nextFrame, side) = placement(at: anchor)
        view.side = side
        placed = (side, anchor, view.model.picksWords)
        if frame != nextFrame {
            setFrame(nextFrame, display: true)
            invalidateShadow()
        }
        if appearing { Self.unhideAppIfHidden() }
        if !isVisible { orderFrontRegardless() }
        if let presentation = hiddenPresentation {
            alphaValue = presentation.alpha
            ignoresMouseEvents = presentation.ignoresMouseEvents
            hiddenPresentation = nil
        }
        if appearing, restoreLostAlpha() { Self.log.fault("candidate box not on screen: alpha 0; made visible again") }
        if appearing, alphaValue > 0 { animateAppearance(from: side) }
        settleCommandPanel(opened: opensBeside)
        Self.publishKeys?(false)
        onPresent?()
        if appearing { checkPresence() }
    }

    private func animateAppearance(from side: Side) {
        guard !CandidateView.reducesMotion, let layer = contentView?.layer else { return }
        let size = layer.bounds.size
        let top = layer.contentsAreFlipped() ? 0 : size.height
        let pivot = CGPoint(x: min(view.textInset, size.width), y: side == .below ? top : size.height - top)
        let d = CGPoint(x: pivot.x - layer.anchorPoint.x * size.width, y: pivot.y - layer.anchorPoint.y * size.height)
        let grown = CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(d.x, d.y, 0), 0.98, 0.98, 1), -d.x, -d.y, 0)
        let scale = CABasicAnimation(keyPath: "transform")
        scale.fromValue = NSValue(caTransform3D: grown)
        scale.toValue = NSValue(caTransform3D: CATransform3DIdentity)
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        let group = CAAnimationGroup()
        group.animations = [scale, fade]
        group.duration = 0.12
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(group, forKey: "appear")
    }

    func prewarm() {
        guard !isVisible, hiddenPresentation == nil else { return }
        view.model = PanelModel(rows: [PanelModel.Row(label: "1", text: "你好 AllInOneIME", kind: .candidate)])
        setFrame(NSRect(origin: frame.origin, size: view.contentSize), display: false)
        scheduleHide()
        orderFrontRegardless()
        display()
        view.model = PanelModel()
    }

    func shows(_ model: PanelModel, anchor: NSRect) -> Bool {
        guard isShowing, view.model == model else { return false }
        let (nextFrame, side) = placement(at: anchor)
        return frame == nextFrame && view.side == side && commandPanelStays(at: anchor)
    }

    func hide() {
        guard isShowing else { return }
        placed = nil
        dropCommandPanel()
        view.minimumWidth = 0
        view.panelHidden()
        _ = CandidateView.chatLook?.mouse(view, nil)
        view.motionShown(false)
        contentView?.layer?.removeAnimation(forKey: "appear")
        scheduleHide()
        Self.publishKeys?(false)
        onPresent?()
    }

    private func scheduleHide() {
        hiddenPresentation = (alphaValue, ignoresMouseEvents)
        alphaValue = 0
        ignoresMouseEvents = true
        let work = DispatchWorkItem { [weak self] in
            guard let self, !self.isShowing else { return }
            self.orderOut(nil)
            self.pendingHide = nil
        }
        pendingHide = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }
}
