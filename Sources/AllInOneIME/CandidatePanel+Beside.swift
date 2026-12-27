import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import QuartzCore

@MainActor
final class KeptCommandPanel {
    static let shared = KeptCommandPanel()

    private(set) lazy var panel: CandidatePanel = {
        let panel = CandidatePanel()
        panel.view.announceAccessibility = { _ in }
        return panel
    }()
    private(set) var isShown = false

    var frame: NSRect? { isShown ? panel.frame : nil }

    func show(_ model: PanelModel, width: CGFloat, screenHeight: CGFloat?, appearance: NSAppearance?) {
        panel.appearance = appearance
        panel.view.screenHeight = screenHeight
        if !isShown { panel.view.minimumWidth = width }
        panel.view.model = model
        panel.view.motionShown(true)
    }

    func place(_ frame: NSRect, side: CandidatePanel.Side, alpha: CGFloat) {
        panel.view.side = side
        if panel.frame != frame {
            panel.setFrame(frame, display: true)
            panel.invalidateShadow()
        }
        panel.alphaValue = alpha
        if !panel.isVisible { panel.orderFrontRegardless() }
        isShown = true
    }

    func hide() {
        guard isShown else { return }
        isShown = false
        panel.view.panelHidden()
        panel.view.motionShown(false)
        panel.view.minimumWidth = 0
        panel.orderOut(nil)
    }
}

extension CandidatePanel {
    func keptWidth(for next: PanelModel, appearing: Bool) -> CGFloat {
        guard !appearing, !next.holdsOnlyChip else { return 0 }
        let was = view.model.commandPanel != nil, stays = next.commandPanel != nil
        if was == stays { return frame.width }
        return stays ? 0 : KeptCommandPanel.shared.frame?.width ?? 0
    }

    func keepCommandPanel(_ model: PanelModel, anchor: NSRect, appearing: Bool) -> Bool {
        guard let command = model.commandPanel else { return false }
        let kept = KeptCommandPanel.shared, opens = !kept.isShown
        kept.show(command, width: appearing ? 0 : frame.width, screenHeight: Self.screen(for: anchor)?.visibleFrame.height, appearance: appearance)
        let (frame, side) = placement(of: kept.panel.view, at: anchor)
        kept.place(frame, side: side, alpha: alphaValue)
        return opens
    }

    func settleCommandPanel(opened: Bool) {
        let kept = KeptCommandPanel.shared
        guard view.model.commandPanel != nil else { return kept.hide() }
        kept.panel.alphaValue = alphaValue
        if opened, alphaValue > 0, let command = kept.frame { slideOut(from: command) }
    }

    func placement(at anchor: NSRect) -> (frame: NSRect, side: Side) {
        let kept = KeptCommandPanel.shared
        guard view.model.commandPanel != nil, kept.isShown else { return placement(of: view, at: anchor) }
        let (command, side) = placement(of: kept.panel.view, at: anchor)
        let visible = Self.screen(for: Self.usable(anchor))?.visibleFrame ?? command
        return (BesideLayout.list(view.contentSize, beside: command, commandIsAboveCaret: side == .above, visible: visible).frame, side)
    }

    private func placement(of view: CandidateView, at anchor: NSRect) -> (frame: NSRect, side: Side) {
        let size = view.contentSize
        let kept = placed.flatMap { Self.onTheSameLine($0.anchor, anchor) ? $0.side : nil }
        let (origin, side) = Self.placement(for: size, anchor: anchor, textInset: view.textInset, keeping: kept)
        return (NSRect(origin: origin, size: size), side)
    }

    private func slideOut(from command: NSRect) {
        guard !CandidateView.reducesMotion, let layer = contentView?.layer else { return }
        let distance: CGFloat = 28
        let slide = CABasicAnimation(keyPath: "transform.translation.x")
        slide.fromValue = frame.minX >= command.maxX ? -distance : frame.maxX <= command.minX ? distance : 0
        slide.toValue = 0
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        let group = CAAnimationGroup()
        group.animations = [slide, fade]
        group.duration = 0.18
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(group, forKey: "appear")
    }
}
