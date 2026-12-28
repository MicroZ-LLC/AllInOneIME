import AllInOneIMEMac
import AppKit

@MainActor
final class GhostLight {
    private struct Suggestion {
        var caret: NSRect
        var text: NSRect
        var field: NSRect?
        var typed: String
        weak var overlay: NSWindow?
    }

    private var panel: NSPanel?
    private var suggestion: Suggestion?
    private var appearance: NSKeyValueObservation?
    private(set) var shows = false
    private(set) var ground = PanelLight.Ground.page(dark: false)
    private let view = PanelLightView(frame: .zero)
    let isAllowed: @MainActor () -> Bool
    var turned: @MainActor () -> Void = {}

    init(isAllowed: @escaping @MainActor () -> Bool) {
        self.isAllowed = isAllowed
        view.displayOptionsChanged = { [weak self] in self?.followDisplayOptions() }
        appearance = NSApplication.shared.observe(\.effectiveAppearance) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.followDisplayOptions() }
        }
    }

    func followDisplayOptions() {
        guard let suggestion, let overlay = suggestion.overlay else { return }
        let shone = shows
        light(suggestion, below: overlay)
        if shows != shone { turned() }
    }

    func show(caret: NSRect, around text: NSRect, field: NSRect?, typed: String, below overlay: NSWindow) {
        let next = Suggestion(caret: caret, text: text, field: field, typed: typed, overlay: overlay)
        suggestion = next
        light(next, below: overlay)
    }

    private func light(_ suggestion: Suggestion, below overlay: NSWindow) {
        guard isAllowed() else { return putOut() }
        let caret = suggestion.caret, text = suggestion.text
        let spill = (caret.height * 0.75).rounded(), lead: CGFloat = 8
        var area = NSRect(x: caret.minX - lead, y: caret.minY - spill, width: max(text.width, caret.height * 9) + lead, height: caret.height + 2 * spill)
        if let field = suggestion.field, field.intersects(area) { area = area.intersection(field) }
        ground = .page(dark: Self.isDark)
        let window = panel ?? Self.makePanel(view)
        panel = window
        window.level = overlay.level
        window.setFrame(area, display: false)
        let place = PanelLightView.Place(caret: CGRect(x: caret.minX - area.minX, y: area.maxY - caret.maxY, width: 2, height: caret.height),
                                         reach: .suggesting, ground: ground)
        view.show(place, in: NSRect(origin: .zero, size: area.size), typed: suggestion.typed, moves: !CandidateView.reducesMotion)
        if !shows, !CandidateView.reducesMotion { view.arrive() }
        shows = true
        resurface(below: overlay)
    }

    func resurface(below overlay: NSWindow) {
        if shows { panel?.order(.below, relativeTo: overlay.windowNumber) }
    }

    func hide() {
        suggestion = nil
        putOut()
    }

    private func putOut() {
        shows = false
        view.still()
        panel?.orderOut(nil)
    }

    private static var isDark: Bool { NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    private static func makePanel(_ view: NSView) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = CandidatePanel.behavior
        panel.contentView = NSView()
        panel.contentView?.addSubview(view)
        return panel
    }
}
