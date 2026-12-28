import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import QuartzCore

@MainActor
final class KeptCommandPanel {
    static let shared = KeptCommandPanel()
    nonisolated static let rowsAlpha: CGFloat = 0.62
    nonisolated static let footerAlpha: CGFloat = 0.45

    private(set) lazy var panel: CandidatePanel = {
        let panel = CandidatePanel()
        panel.view.announceAccessibility = { _ in }
        return panel
    }()
    private(set) var isShown = false
    private(set) var gaveWayAt: Place?

    struct Place: Equatable {
        var anchor: NSRect
        var visible: NSRect?
        var command: PanelModel?
        var rows: Int
    }

    private var caret = NSRect.zero
    private var replaced: PanelModel?
    private var readBackTo: CGFloat?

    var frame: NSRect? { isShown ? panel.frame : nil }
    var kept: BesideLayout.Kept? { frame.map { BesideLayout.Kept(command: $0, caret: caret) } }

    func show(_ model: PanelModel, replacing old: CandidateView?, screenHeight: CGFloat?, appearance: NSAppearance?) {
        panel.appearance = appearance
        panel.view.screenHeight = screenHeight
        if !isShown, gaveWayAt == nil {
            panel.view.minimumWidth = old?.contentSize.width ?? 0
            panel.view.keptFooter = old?.showsFooter ?? true
            replaced = old?.model
            readBackTo = old?.scrolled
        }
        let opens = !isShown
        panel.view.model = replaced.map { model.withHints(of: $0) } ?? model
        if opens, let readBackTo { panel.view.scrollRows(to: readBackTo) }
        panel.view.motionShown(true)
    }

    func place(_ frame: NSRect, side: CandidatePanel.Side, caret: NSRect, alpha: CGFloat) {
        self.caret = caret
        panel.view.side = side
        if panel.frame != frame {
            panel.setFrame(frame, display: true)
            panel.invalidateShadow()
        }
        panel.alphaValue = alpha
        if !panel.isVisible { panel.orderFrontRegardless() }
        isShown = true
        gaveWayAt = nil
    }

    func readOn(in view: CandidateView) {
        guard let scrolled = panel.view.scrolled, view.model == replaced else { return }
        view.scrollRows(to: scrolled)
    }

    func giveWay(at place: Place) {
        gaveWayAt = place
        readBackTo = panel.view.scrolled
        takeDown()
    }

    func hide() {
        guard isShown || gaveWayAt != nil else { return }
        gaveWayAt = nil
        replaced = nil
        readBackTo = nil
        panel.view.model = PanelModel()
        panel.view.minimumWidth = 0
        takeDown()
    }

    private func takeDown() {
        isShown = false
        panel.view.panelHidden()
        _ = CandidateView.chatLook?.mouse(panel.view, nil)
        panel.view.motionShown(false)
        panel.orderOut(nil)
    }
}

extension PanelModel {
    func withHints(of old: PanelModel) -> PanelModel {
        var model = self
        (model.footer, model.hints, model.note, model.detail) = (old.footer, old.hints, old.note, old.detail)
        if case .hint = old.status, status == .none { (model.status, model.statusIcon) = (old.status, old.statusIcon) }
        return model
    }
}

extension CandidateView {
    func scrollRows(to offset: CGFloat) { scrollRows(by: offset - (scrolled ?? rowsShift)) }

    func dimmedWhenKept(_ alpha: CGFloat, _ draw: () -> Void) {
        guard keptFooter != nil, let context = NSGraphicsContext.current?.cgContext else { return draw() }
        context.saveGState()
        context.setAlpha(alpha)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        draw()
        context.endTransparencyLayer()
        context.restoreGState()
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
        guard var command = model.commandPanel, KeptCommandPanel.shared.gaveWayAt != Self.place(of: model, at: anchor) else { return false }
        if command.detail == model.detail { command.detail = nil }
        let kept = KeptCommandPanel.shared, opens = !kept.isShown
        kept.show(command, replacing: appearing ? nil : view, screenHeight: Self.screen(for: anchor)?.visibleFrame.height, appearance: appearance)
        placeCommandPanel(at: anchor)
        return opens
    }

    func fill(with model: PanelModel, at anchor: NSRect) {
        view.model = model
        fitBesideCommand(at: anchor)
    }

    private func fitBesideCommand(at anchor: NSRect) {
        guard let room = roomWhereNothingFits(at: anchor) else { return }
        let fullHeight = view.screenHeight
        view.screenHeight = room + 2 * CandidateView.Metrics.screenMargin
        guard roomWhereNothingFits(at: anchor) != nil else { return }
        view.screenHeight = fullHeight
        KeptCommandPanel.shared.giveWay(at: Self.place(of: view.model, at: anchor))
    }

    private static func place(of list: PanelModel, at anchor: NSRect) -> KeptCommandPanel.Place {
        KeptCommandPanel.Place(anchor: anchor, visible: screen(for: anchor)?.visibleFrame, command: list.commandPanel, rows: list.rows.count)
    }

    private func roomWhereNothingFits(at anchor: NSRect) -> CGFloat? {
        guard let (kept, side, visible) = commandToStandBeside(at: anchor) else { return nil }
        return BesideLayout.roomWhereNothingFits(view.contentSize, beside: kept, commandIsAboveCaret: side == .above, visible: visible)
    }

    private func commandToStandBeside(at anchor: NSRect) -> (kept: BesideLayout.Kept, side: Side, visible: NSRect)? {
        let kept = KeptCommandPanel.shared
        guard view.model.commandPanel != nil, kept.isShown else { return nil }
        let (command, side) = placement(of: kept.panel.view, at: anchor), caret = Self.usable(anchor)
        return (BesideLayout.Kept(command: command, caret: caret), side, Self.screen(for: caret)?.visibleFrame ?? command)
    }

    private func placeCommandPanel(at anchor: NSRect) {
        let kept = KeptCommandPanel.shared
        let (commandFrame, side) = placement(of: kept.panel.view, at: anchor)
        kept.place(commandFrame, side: side, caret: Self.usable(anchor), alpha: alphaValue)
    }

    func placeBothPanels(at anchor: NSRect) {
        view.screenHeight = Self.screen(for: anchor)?.visibleFrame.height
        _ = keepCommandPanel(view.model, anchor: anchor, appearing: false)
        fitBesideCommand(at: anchor)
        let (nextFrame, side) = placement(at: anchor)
        view.side = side
        setFrame(nextFrame, display: true)
        onPresent?()
    }

    var staysOnScreen: Bool {
        view.model.commandPanel == nil && NSScreen.screens.contains { $0.frame.intersects(frame) }
    }

    func commandPanelStays(at anchor: NSRect) -> Bool {
        let kept = KeptCommandPanel.shared
        guard let shown = kept.frame else { return kept.gaveWayAt.map { $0 == Self.place(of: view.model, at: anchor) } ?? true }
        return shown == placement(of: kept.panel.view, at: anchor).frame
    }

    func dropCommandPanel() {
        KeptCommandPanel.shared.hide()
        if view.model.commandPanel != nil { view.model.commandPanel = nil }
    }

    func settleCommandPanel(opened: Bool) {
        let kept = KeptCommandPanel.shared
        guard view.model.commandPanel != nil else {
            kept.readOn(in: view)
            return kept.hide()
        }
        kept.panel.alphaValue = alphaValue
        if opened, alphaValue > 0, let command = kept.frame { slideOut(from: command) }
    }

    func placement(at anchor: NSRect) -> (frame: NSRect, side: Side) {
        guard let (kept, side, visible) = commandToStandBeside(at: anchor) else { return placement(of: view, at: anchor) }
        return (BesideLayout.list(view.contentSize, beside: kept, commandIsAboveCaret: side == .above, visible: visible).frame, side)
    }

    private func placement(of view: CandidateView, at anchor: NSRect) -> (frame: NSRect, side: Side) {
        let size = view.contentSize
        let kept = placed.flatMap { placed in
            let turnsToWords = view.model.picksWords && !placed.picksWords
            return !turnsToWords && Self.onTheSameLine(placed.anchor, anchor) ? placed.side : nil
        }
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
