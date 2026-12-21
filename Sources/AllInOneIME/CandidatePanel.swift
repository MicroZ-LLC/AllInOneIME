import AllInOneIMECore
import AppKit
import os
import QuartzCore

final class CandidatePanel: NSPanel {
    private(set) static var shared = CandidatePanel()

    static var invisible = false

    static var publishKeys: ((_ preparing: Bool) -> Void)?

    static var surroundings = Surroundings()

    static var recheckDelay: TimeInterval = 0.25

    enum Side: Equatable {
        case below, above
    }

    var owner: AnyObject? {
        get { view.pointer.owner }
        set { view.pointer.take(by: newValue, .none) }
    }
    let view: CandidateView
    private var pendingHide: DispatchWorkItem?
    private var hiddenPresentation: (alpha: CGFloat, ignoresMouseEvents: Bool)?
    private var placed: (side: Side, anchor: NSRect)?

    var isShowing: Bool { isVisible && pendingHide == nil }

    typealias Handlers = PanelPointer<CandidateView.ChipPart>.Handlers

    func take(by owner: AnyObject, _ handlers: Handlers) {
        view.pointer.take(by: owner, handlers)
    }

    var onPresent: (() -> Void)?
    var onReplace: ((CandidatePanel) -> Void)?

    private var checkingPresence = false
    private static var presenceIgnoredUntil = Date.distantPast
    private static let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")
    private var screenEvents: ScreenEvents?

    init(view: CandidateView = CandidateView()) {
        self.view = view
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 80),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.cursorWindow)) - 100)
        collectionBehavior = Self.behavior
        acceptsMouseMovedEvents = true
        view.drawsBackground = false
        view.removeFromSuperview()
        contentView = Self.glass(around: view)
        screenEvents = ScreenEvents({ [weak self] in self?.resurface() }, returned: { Self.displayReturned($0) })
    }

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

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(_ model: PanelModel, anchor: NSRect) {
        let appearing = !isShowing
        if appearing { Self.publishKeys?(true) }
        pendingHide?.cancel()
        pendingHide = nil
        view.screenHeight = Self.screen(for: anchor)?.visibleFrame.height
        view.minimumWidth = appearing ? 0 : frame.width
        view.model = model
        view.voiceBarsShown(true)
        let (nextFrame, side) = placement(at: anchor)
        view.side = side
        placed = (side, anchor)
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
        return frame == nextFrame && view.side == side
    }

    func hide() {
        guard isShowing else { return }
        placed = nil
        view.minimumWidth = 0
        view.panelHidden()
        _ = CandidateView.chatLook?.mouse(view, nil)
        view.voiceBarsShown(false)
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

    static func unhideAppIfHidden() {
        if surroundings.appHidden() { surroundings.unhideApp() }
    }

    @discardableResult
    private func restoreLostAlpha() -> Bool {
        guard alphaValue == 0, hiddenPresentation == nil, !Self.invisible else { return false }
        alphaValue = 1
        ignoresMouseEvents = false
        return true
    }

    static let behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

    private func putBack(reorder: Bool) {
        Self.unhideAppIfHidden()
        restoreLostAlpha()
        collectionBehavior = []
        collectionBehavior = Self.behavior
        moveOntoScreen()
        if reorder { orderOut(nil) }
        orderFrontRegardless()
    }

    private func moveOntoScreen() {
        guard let anchor = placed?.anchor, !NSScreen.screens.isEmpty, !NSScreen.screens.contains(where: { $0.frame.intersects(frame) }) else { return }
        Self.log.notice("candidate box on no screen: placed again for its caret")
        let next = placement(at: anchor)
        view.side = next.side
        setFrame(next.frame, display: true)
    }

    private func resurface() {
        guard isShowing else { return }
        putBack(reorder: false)
        checkPresence()
    }

    func checkPresence() {
        guard !checkingPresence else { return }
        checkingPresence = true
        DispatchQueue.main.async { [weak self] in self?.presence(.first) }
    }

    private enum PresenceStep { case first, again, reordered, fresh }

    private func presence(_ step: PresenceStep) {
        guard isShowing, !Self.invisible, Date() >= Self.presenceIgnoredUntil else {
            if isShowing, !Self.invisible { Self.log.notice("candidate box presence check skipped: given up on it a moment ago") }
            checkingPresence = false
            return
        }
        let surroundings = Self.surroundings
        let server = surroundings.windowServer(windowNumber)
        let absence = Self.absence(appHidden: surroundings.appHidden(), server: server, alpha: alphaValue, frame: frame)
        if absence == nil, server == .unknown, step == .first {
            return DispatchQueue.main.asyncAfter(deadline: .now() + Self.recheckDelay) { [weak self] in self?.presence(.again) }
        }
        guard let absence else {
            if step == .reordered || step == .fresh {
                Self.log.notice("candidate box back on screen (\(step == .fresh ? "a fresh window" : "ordered in again", privacy: .public))")
            }
            checkingPresence = false
            return
        }
        switch step {
        case .first:
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.recheckDelay) { [weak self] in self?.presence(.again) }
        case .again:
            Self.log.fault("candidate box not on screen: \(absence.rawValue, privacy: .public), on the active Space: \(self.isOnActiveSpace, privacy: .public), on all Spaces: \(self.collectionBehavior.contains(.canJoinAllSpaces), privacy: .public); ordered in again")
            putBack(reorder: true)
            DispatchQueue.main.async { [weak self] in self?.presence(.reordered) }
        case .reordered:
            checkingPresence = false
            guard self === Self.shared else {
                return Self.log.fault("candidate box not on screen: \(absence.rawValue, privacy: .public), still, after ordering it in again")
            }
            Self.log.fault("candidate box not on screen: \(absence.rawValue, privacy: .public), still, after ordering it in again; a fresh window")
            let fresh = replace()
            fresh.checkingPresence = true
            DispatchQueue.main.async { [weak fresh] in fresh?.presence(.fresh) }
        case .fresh:
            checkingPresence = false
            Self.presenceIgnoredUntil = Date().addingTimeInterval(600)
            Self.log.fault("candidate box not on screen: \(absence.rawValue, privacy: .public), even in a fresh window")
        }
    }

    static func displayReturned(_ event: Notification.Name) {
        guard presenceIgnoredUntil > Date() else { return }
        presenceIgnoredUntil = .distantPast
        log.notice("candidate box: \(event.rawValue, privacy: .public), its presence checked again")
    }

    @discardableResult
    func replace() -> CandidatePanel {
        let fresh = CandidatePanel(view: view)
        fresh.appearance = appearance
        (fresh.alphaValue, fresh.ignoresMouseEvents) = (alphaValue, ignoresMouseEvents)
        (fresh.hiddenPresentation, fresh.placed) = (hiddenPresentation, placed)
        (fresh.onPresent, fresh.onReplace) = (onPresent, onReplace)
        fresh.setFrame(frame, display: true)
        if isVisible { fresh.orderFrontRegardless() }
        pendingHide?.cancel()
        pendingHide = nil
        (onPresent, onReplace, screenEvents) = (nil, nil, nil)
        orderOut(nil)
        if Self.shared === self { Self.shared = fresh }
        fresh.onReplace?(fresh)
        fresh.onPresent?()
        return fresh
    }

    static func absence(appHidden: Bool, server: WindowServerView, alpha: CGFloat, frame: NSRect,
                        screens: [NSRect] = NSScreen.screens.map(\.frame)) -> Absence? {
        if appHidden { return .hiddenApp }
        if alpha == 0 { return .transparent }
        switch server {
        case .missing: return .windowServerOff
        case .unknown: return nil
        case let .window(onScreen, serverAlpha, serverFrame):
            if !onScreen { return .windowServerOff }
            if serverAlpha < 0.01 { return .transparent }
            if !screens.isEmpty, !screens.contains(where: { $0.intersects(serverFrame) }) { return .frame }
            return serverFrame.intersects(frame) ? nil : .frame
        }
    }

    enum Absence: String {
        case hiddenApp = "hidden app"
        case windowServerOff = "window server off"
        case transparent = "alpha 0"
        case frame = "frame"
    }

    enum WindowServerView: Equatable {
        case missing
        case unknown
        case window(onScreen: Bool, alpha: CGFloat, frame: NSRect)
    }

    struct Surroundings {
        var appHidden: () -> Bool = { NSApp.isHidden }
        var unhideApp: () -> Void = { NSApp.unhideWithoutActivation() }
        var windowServer: (Int) -> WindowServerView = { CandidatePanel.windowServerView(of: $0) }
    }

    static func windowServerView(of number: Int) -> WindowServerView {
        guard number > 0 else { return .missing }
        var ids: [UnsafeRawPointer?] = [UnsafeRawPointer(bitPattern: UInt(number))]
        guard let list = CFArrayCreate(nil, &ids, 1, nil),
              let windows = CGWindowListCreateDescriptionFromArray(list) as? [[String: Any]] else { return .unknown }
        guard let window = windows.first(where: { ($0[kCGWindowNumber as String] as? NSNumber)?.intValue == number }) else {
            return .missing
        }
        guard let bounds = window[kCGWindowBounds as String] as? NSDictionary,
              let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary), !rect.isEmpty else { return .unknown }
        let onScreen = (window[kCGWindowIsOnscreen as String] as? NSNumber)?.boolValue ?? false
        let alpha = (window[kCGWindowAlpha as String] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 1
        let top = NSScreen.screens.first?.frame.maxY ?? rect.maxY
        return .window(onScreen: onScreen, alpha: alpha, frame: NSRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height))
    }

    private func placement(at anchor: NSRect) -> (frame: NSRect, side: Side) {
        let size = view.contentSize
        let kept = placed.flatMap { Self.onTheSameLine($0.anchor, anchor) ? $0.side : nil }
        let (origin, side) = Self.placement(for: size, anchor: anchor, textInset: view.textInset, keeping: kept)
        return (NSRect(origin: origin, size: size), side)
    }

    static func placement(for size: NSSize, anchor rawAnchor: NSRect, textInset: CGFloat = CandidateView.Metrics.textInsetX,
                          keeping kept: Side? = nil) -> (origin: NSPoint, side: Side) {
        let anchor = usable(rawAnchor)
        let screen = screen(for: anchor)
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let gap: CGFloat = 4
        let below = anchor.minY - gap - size.height, above = anchor.maxY + gap
        let roomBelow = below >= visible.minY, roomAbove = above + size.height <= visible.maxY
        let side: Side = kept == .above && roomAbove ? .above
            : roomBelow ? .below
            : roomAbove ? .above
            : anchor.minY - visible.minY >= visible.maxY - anchor.maxY ? .below : .above
        let x = min(max(anchor.minX - textInset, visible.minX), visible.maxX - size.width)
        let y = min(max(side == .below ? below : above, visible.minY), visible.maxY - size.height)
        return (NSPoint(x: x, y: y), side)
    }

    static func onTheSameLine(_ a: NSRect, _ b: NSRect) -> Bool {
        let (a, b) = (usable(a), usable(b))
        return b.midY >= a.minY - 1 && b.midY <= a.maxY + 1
    }

    static func usable(_ anchor: NSRect) -> NSRect {
        guard anchor.origin == .zero || !anchor.origin.x.isFinite || !anchor.origin.y.isFinite else { return anchor }
        let mouse = NSEvent.mouseLocation
        return NSRect(x: mouse.x, y: mouse.y - 18, width: 0, height: 18)
    }

    static func screen(for anchor: NSRect) -> NSScreen? {
        let anchor = usable(anchor)
        return NSScreen.screens.first { $0.frame.contains(anchor.origin) } ?? NSScreen.main
    }
}

final class CandidateView: NSView {
    struct Icon: Equatable {
        var symbol: String
        var color: NSColor
        var emoji: String? = nil
        var image: String? = nil
        var item: String? = nil
    }

    typealias Chip = PanelModel.Chip
    typealias ChipPart = PanelModel.ChipPart

    enum Metrics {
        static let padding: CGFloat = 6
        static let rowInsetX: CGFloat = 8
        static let rowInsetY: CGFloat = 5
        static let labelGap: CGFloat = 10
        static let maxTextWidth: CGFloat = 520
        static let minWidth: CGFloat = 280
        static let cornerRadius: CGFloat = 16
        static let rowRadius: CGFloat = 10
        static let footerGap: CGFloat = 7
        static let screenMargin: CGFloat = 8
        static let keycapSize: CGFloat = 20
        static let keycapRadius: CGFloat = 6
        static let labelWidth: CGFloat = keycapSize
        static let iconSize: CGFloat = 20
        static let iconGap: CGFloat = 8
        static let textInsetX: CGFloat = padding + rowInsetX + labelWidth + labelGap
        static let cellLabelGap: CGFloat = 6
        static let cellSpacing: CGFloat = 4
        static let cellLineSpacing: CGFloat = 2
        static let ruleClearance: CGFloat = 4
        static let readableContrast: CGFloat = 5
        static let descriptionGap: CGFloat = 6
        static let maxRowWidth: CGFloat = 600
        static let maxCellTextWidth: CGFloat = 280
        static let chipInsetX: CGFloat = 8
        static let chipInsetY: CGFloat = 3
        static let chipGap: CGFloat = 4
        static let trailingGap: CGFloat = 14
        static let tagInsetX: CGFloat = 7
        static let tagHeight: CGFloat = 19
        static let smallKeycapHeight: CGFloat = 17
        static let hintGap: CGFloat = 14
        static let headerRowGap: CGFloat = 5
        static let handoffInsetX: CGFloat = 4
        static let handoffInsetY: CGFloat = 3
        static let handoffGap: CGFloat = 6
        static let handoffTitleGap: CGFloat = 2
        static let pillHeight: CGFloat = 24
        static let pillInsetX: CGFloat = 8
        static let pillGap: CGFloat = 6
        static let stripGap: CGFloat = 3
        static let skeletonBars: [CGFloat] = [0.82, 0.64, 0.74]
        static let skeletonBarHeight: CGFloat = 10
    }

    enum Fonts {
        static let candidate = NSFont.systemFont(ofSize: 16)
        static let english = NSFont.systemFont(ofSize: 15)
        static let chinese = NSFont.systemFont(ofSize: 14)
        static let selectedCandidate = NSFont.systemFont(ofSize: 16, weight: .medium)
        static let selectedEnglish = NSFont.systemFont(ofSize: 15, weight: .medium)
        static let selectedChinese = NSFont.systemFont(ofSize: 14, weight: .medium)
        static let comment = NSFont.systemFont(ofSize: 12)
        static let secondLine = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        static let label = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        static let status = NSFont.systemFont(ofSize: 13)
        static let footer = NSFont.systemFont(ofSize: 12)
        static let detail = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        static let key = NSFont.systemFont(ofSize: 11, weight: .medium)
        static let chip = NSFont.systemFont(ofSize: 13, weight: .medium)
        static let tag = NSFont.systemFont(ofSize: 12, weight: .medium)
        static let action = NSFont.systemFont(ofSize: 12, weight: .medium)
        static let value = NSFont.monospacedDigitSystemFont(ofSize: 22, weight: .semibold)
        static let lead = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        static let pill = NSFont.systemFont(ofSize: 14)
        static let pillLabel = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        static let handoff = NSFont.systemFont(ofSize: 13)

        static func text(for kind: PanelModel.Row.Kind, selected: Bool = false) -> NSFont {
            switch kind {
            case .candidate: return selected ? selectedCandidate : candidate
            case .original: return selected ? selectedChinese : chinese
            case .translation: return selected ? selectedEnglish : english
            }
        }
    }

    static let background = NSColor(name: "AllInOneIMEPanelBackground") { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(white: 0.16, alpha: 0.98) : NSColor(white: 0.995, alpha: 0.98)
    }

    struct Palette {
        var rowComment: NSColor
        var pillNumber: NSColor
        var footerColor: NSColor
        var selectedFill: NSColor
        var selectedBorder: NSColor?
        var selectedBorderWidth: CGFloat
        var selectedInk: NSColor
    }

    static func palette(appearance: NSAppearance, increaseContrast: Bool) -> Palette {
        let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        var accent = NSColor.controlAccentColor, panel = background, ink = accent
        appearance.performAsCurrentDrawingAppearance {
            accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
            panel = background.usingColorSpace(.sRGB) ?? .white
            ink = accentInk(dark: dark)
        }
        let tint = selectionTint(accent: accent, background: panel, dark: dark)
        let highlight = panel.withAlphaComponent(1).blended(withFraction: tint.alpha, of: tint.color) ?? panel
        ink = readableInk(ink, over: highlight, dark: dark)
        guard increaseContrast else {
            return Palette(rowComment: .secondaryLabelColor, pillNumber: .secondaryLabelColor, footerColor: .secondaryLabelColor,
                           selectedFill: tint.color.withAlphaComponent(tint.alpha), selectedBorder: nil, selectedBorderWidth: 0,
                           selectedInk: ink)
        }
        let solid = panel.withAlphaComponent(1).blended(withFraction: min(tint.alpha + 0.15, 0.7), of: tint.color) ?? tint.color
        return Palette(rowComment: .labelColor, pillNumber: .labelColor, footerColor: .labelColor, selectedFill: solid, selectedBorder: .controlAccentColor,
                       selectedBorderWidth: 1, selectedInk: .labelColor)
    }

    private static func readableInk(_ ink: NSColor, over highlight: NSColor, dark: Bool) -> NSColor {
        let target: NSColor = dark ? .white : .black
        for step in stride(from: CGFloat(0), through: 1, by: 0.05) {
            let candidate = step == 0 ? ink : ink.blended(withFraction: step, of: target) ?? ink
            if candidate.contrastRatio(over: highlight) >= Metrics.readableContrast { return candidate }
        }
        return target
    }

    static var increasesContrast: Bool { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }

    private static func selectionTint(accent: NSColor, background: NSColor, dark: Bool) -> (color: NSColor, alpha: CGFloat) {
        let key = TintKey(accent: [accent.redComponent, accent.greenComponent, accent.blueComponent], dark: dark)
        if let tint = tints[key] { return tint }
        var tint = (color: accent, alpha: CGFloat(0.5))
        search: for shade in stride(from: CGFloat(0), through: 0.9, by: 0.1) {
            let color = shade == 0 ? accent : accent.blended(withFraction: shade, of: dark ? .white : .black) ?? accent
            for alpha in stride(from: dark ? CGFloat(0.28) : 0.14, through: 0.5, by: 0.01)
            where color.withAlphaComponent(alpha).contrastRatio(over: background) >= 1.6 {
                tint = (color, alpha)
                break search
            }
        }
        tints[key] = tint
        return tint
    }

    private struct TintKey: Hashable {
        var accent: [CGFloat]
        var dark: Bool
    }
    private static var tints: [TintKey: (color: NSColor, alpha: CGFloat)] = [:]

    struct RowLayout {
        var frame: NSRect
        var textFrame: NSRect
        var labelFrame: NSRect
        var iconFrame: NSRect?
        var cut: CGFloat?
        var lineMidY: CGFloat
        var header = false
        var drawn: PanelModel.Row?
        var parts: RowParts?
    }

    private lazy var accessibility = PanelAccessibility(view: self)
    var announceAccessibility: (String) -> Void = { PanelAccessibility.announce($0) }

    var drawsBackground = true

    var model = PanelModel() {
        didSet {
            guard model != oldValue else { return }
            icons = model.rows.map { $0.icon.map(Icon.init) }
            if model.chat == nil { _ = Self.chatLook?.mouse(self, nil) }
            if !keepsScroll(from: oldValue) { scrolled = nil }
            relayout()
            retargetFocus(from: oldValue)
            accessibility.changed(from: oldValue, to: model) { [weak self] in self?.announceAccessibility($0) }
        }
    }

    private func keepsScroll(from old: PanelModel) -> Bool {
        guard let scrolled, scrolled < overflow - 0.5, model.transcript, old.transcript else { return false }
        return model.rows.count == old.rows.count && model.highlighted == old.highlighted && (chatLook == nil || model.inputLine == old.inputLine)
    }

    var side: CandidatePanel.Side = .below {
        didSet { if side != oldValue, model.candidates != nil { relayout() } }
    }

    var screenHeight: CGFloat? {
        didSet { if screenHeight != oldValue { relayout() } }
    }
    var maxHeight: CGFloat? { screenHeight.map { model.transcript ? floor($0 / 2) : $0 - 2 * Metrics.screenMargin } }

    var minimumWidth: CGFloat = 0 {
        didSet { if minimumWidth != oldValue, ceil(max(naturalWidth, minimumWidth)) != contentSize.width { relayout() } }
    }
    private var naturalWidth: CGFloat = 0
    var rowsShift: CGFloat = 0
    var rowsClip: NSRect?
    var scrolled: CGFloat?

    let pointer = PanelPointer<ChipPart>()
    private(set) var hovered: Int? {
        didSet {
            guard hovered != oldValue else { return }
            needsDisplay = true
            onHover?(hovered)
        }
    }
    var onHover: ((Int?) -> Void)?
    private(set) var hoveredChip: ChipPart? {
        didSet { if hoveredChip != oldValue { needsDisplay = true } }
    }
    private(set) var hoveredHandoff: Int? {
        didSet { if hoveredHandoff != oldValue { needsDisplay = true } }
    }
    private(set) var chipFrames: (source: NSRect, arrow: NSRect, target: NSRect, whole: NSRect)?
    private var pendingScroll: CGFloat = 0
    private(set) var contentSize = NSSize(width: Metrics.minWidth, height: 40)
    private(set) var textInset = Metrics.textInsetX
    var rowLayouts: [RowLayout] = []
    private(set) var icons: [Icon?] = []
    var statusFrame: NSRect?
    private(set) var headerFrame: NSRect?
    var candidatesFrame: NSRect?
    var pills: [(frame: NSRect, label: String, text: String)] = []
    struct HandoffTarget {
        var shortcut: String
        var name: String
        var keycapFrame: NSRect
        var targetFrame: NSRect
    }
    private(set) var handoffTitleFrame: NSRect?
    private(set) var handoffTargets: [HandoffTarget] = []
    var inputFrame: NSRect?
    var topRuleY: CGFloat?
    var skeletons: [(frame: NSRect, keycap: NSRect?, bar: NSRect)] = []
    private var shimmer: ShimmerView?
    var footerY: CGFloat = 0
    var focus = FocusAnimation(at: 0)
    var focusLink: CADisplayLink?
    var focusShown: CGFloat?

    static var itemIcon: (String) -> NSImage? = { _ in nil }
    static let itemIconsLoaded = Notification.Name("AllInOneIMEItemIconsLoaded")
    private var itemIconsLoaded: NSObjectProtocol?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        relayout()
        itemIconsLoaded = NotificationCenter.default.addObserver(forName: Self.itemIconsLoaded, object: nil, queue: .main) {
            [weak self] note in
            guard let self, let paths = note.userInfo?["paths"] as? Set<String>,
                  icons.contains(where: { $0?.item.map(paths.contains) == true }) else { return }
            needsDisplay = true
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    deinit {
        if let itemIconsLoaded { NotificationCenter.default.removeObserver(itemIconsLoaded) }
    }

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    var isDark: Bool { effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }

    func isHeader(_ index: Int) -> Bool {
        index == 0 && !model.horizontal && !model.transcript && model.rows.first.map { $0.kind == .original && $0.label == "0" } == true
    }

    private func relayout() {
        let p = Metrics.padding
        var y = p
        var widest: CGFloat = 0
        rowLayouts = []
        let horizontal = model.horizontal && !model.rows.isEmpty
        let labels = horizontal ? [] : model.rows.map { $0.label.isEmpty ? 0 : Self.keycapWidth($0.label) }
        let labelColumn = chatLook?.labelColumn ?? ((labels.max() ?? 0) > 0 ? max(labels.max() ?? 0, Metrics.keycapSize) + Metrics.labelGap : 0)
        let inset = p + Metrics.rowInsetX + labelColumn
        chipFrames = nil
        if let chip = model.chip {
            let frames = layoutChip(chip, top: y)
            chipFrames = frames
            widest = max(widest, frames.whole.maxX - inset - Metrics.rowInsetX)
            let alone = model.rows.isEmpty && model.status == .none && model.footer.isEmpty && model.inputText == nil && model.header.isEmpty
                && model.candidates == nil
            y = frames.whole.maxY + (alone ? 0 : Metrics.chipGap)
        }
        handoffTitleFrame = nil
        handoffTargets = []
        if let handoff = model.handoff {
            let laidOut = layoutHandoff(handoff, top: y)
            widest = max(widest, laidOut.width + p + Metrics.rowInsetX - inset)
            y = laidOut.bottom
        }
        inputFrame = nil
        if chatLook == nil, let input = inputString() {
            let size = Self.measure(input, minHeight: 0)
            widest = max(widest, size.width + p + Metrics.rowInsetX - inset)
            inputFrame = NSRect(x: p + Metrics.rowInsetX, y: y + Metrics.rowInsetY, width: Metrics.maxTextWidth, height: size.height)
            y += size.height + 2 * Metrics.rowInsetY
        }
        topRuleY = model.handoff != nil || inputFrame != nil ? y : nil
        candidatesFrame = nil
        pills = []
        let strip = model.candidates.map(layoutPills)
        func layoutCandidates(_ strip: (pills: [(frame: NSRect, label: String, text: String)], width: CGFloat), top: CGFloat) -> CGFloat {
            widest = max(widest, strip.width + p + Metrics.rowInsetX - inset)
            let origin = NSPoint(x: p + Metrics.rowInsetX, y: top + Metrics.rowInsetY)
            candidatesFrame = NSRect(origin: origin, size: NSSize(width: strip.width, height: Metrics.pillHeight + Metrics.stripGap))
            let dy = origin.y + (side == .below ? 0 : Metrics.stripGap)
            pills = strip.pills.map { ($0.frame.offsetBy(dx: origin.x, dy: dy), $0.label, $0.text) }
            return top + Metrics.pillHeight + Metrics.stripGap + 2 * Metrics.rowInsetY
        }
        if side == .below, chatLook == nil, let strip { y = layoutCandidates(strip, top: y) }
        headerFrame = nil
        if let header = headerString() {
            let size = Self.measure(header, minHeight: 0)
            widest = max(widest, size.width + p + Metrics.rowInsetX - inset)
            headerFrame = NSRect(x: p + Metrics.rowInsetX, y: y + Metrics.rowInsetY, width: Metrics.maxTextWidth, height: size.height)
            y += size.height + 2 * Metrics.rowInsetY
        }
        var cellsWidth: CGFloat = 0; y += topRuleY == y ? Metrics.ruleClearance : 0
        if horizontal { (y, cellsWidth) = layoutCells(top: y) }
        let rowsTop = y
        textInset = horizontal ? rowLayouts.first?.textFrame.minX ?? Metrics.textInsetX : model.rows.isEmpty && model.isWaiting && model.numberedRowsComing ? Metrics.textInsetX : inset
        let iconColumn = model.rows.contains { $0.icon != nil } ? Metrics.iconSize + Metrics.iconGap : 0
        for (index, row) in model.rows.enumerated() where !horizontal {
            let laidOut = chatLook?.layoutRow(self, row, top: y, inset: inset)
                ?? layoutRow(row, index: index, top: y, inset: inset, labelWidth: labels[index], columns: (labelColumn, iconColumn))
            rowLayouts.append(laidOut.layout)
            widest = max(widest, laidOut.width)
            y = laidOut.layout.frame.maxY + (laidOut.layout.header ? Metrics.headerRowGap : 0)
        }
        skeletons = []
        if !horizontal, !model.transcript, model.pending > 0 {
            let font = Fonts.english
            let height = max(ceil(font.ascender - font.descender + font.leading), labelColumn > 0 ? Metrics.keycapSize : 0) + 2 * Metrics.rowInsetY
            for _ in 0..<min(model.pending, Metrics.skeletonBars.count) {
                skeletons.append((NSRect(x: p, y: y, width: 0, height: height), nil, .zero))
                y += height
            }
        }
        let rowsBottom = y

        statusFrame = nil
        let compact = (model.rows.isEmpty || model.chip != nil) && model.footer.isEmpty
        let statusX = model.rows.isEmpty ? p + Metrics.rowInsetX : inset
        if let status = statusString() {
            let size = Self.measure(status, minHeight: 0)
            widest = max(widest, size.width + statusX - inset)
            statusFrame = NSRect(x: statusX, y: y + Metrics.rowInsetY, width: Metrics.maxTextWidth, height: size.height)
            y += size.height + 2 * Metrics.rowInsetY
        }
        if let field = chatLook?.layoutInput(self, top: y, inset: inset) { (y, widest) = (field.bottom, max(widest, field.width)) }
        if side == .above || chatLook != nil, let strip { y = layoutCandidates(strip, top: y) }

        var width = horizontal ? max(cellsWidth, widest > 0 ? inset + widest + Metrics.rowInsetX + p : 0)
            : max(compact ? 0 : Metrics.minWidth, inset + widest + Metrics.rowInsetX + p, model.rows.isEmpty && model.isWaiting && model.numberedRowsComing ? textInset + Metrics.maxTextWidth + Metrics.rowInsetX + p : 0)
        if !model.footer.isEmpty || !model.hints.isEmpty || model.note != nil || model.detail != nil {
            let footer = footerWidth()
            width = max(width, ceil(footer) + 2 * (p + Metrics.rowInsetX))
            footerY = y + Metrics.footerGap
            y = footerY + 1 + Metrics.footerGap + Metrics.smallKeycapHeight
        }
        naturalWidth = width
        width = max(width, minimumWidth)
        for i in rowLayouts.indices where !horizontal {
            rowLayouts[i].frame.size.width = width - 2 * p
        }
        for i in skeletons.indices {
            let midY = skeletons[i].frame.midY
            let room = width - p - Metrics.rowInsetX - inset
            skeletons[i].frame.size.width = width - 2 * p
            skeletons[i].keycap = labelColumn > 0
                ? NSRect(x: p + Metrics.rowInsetX, y: (midY - Metrics.keycapSize / 2).rounded(), width: Metrics.keycapSize, height: Metrics.keycapSize) : nil
            skeletons[i].bar = NSRect(x: inset, y: (midY - Metrics.skeletonBarHeight / 2).rounded(),
                                      width: (room * Metrics.skeletonBars[i % Metrics.skeletonBars.count]).rounded(), height: Metrics.skeletonBarHeight)
        }
        fitRows(height: ceil(y + p), rowsTop: rowsTop, rowsBottom: rowsBottom, width: width)
        contentSize = NSSize(width: ceil(width), height: min(ceil(y + p), ceil(y + p) - overflow))
        updateMotion()
        needsDisplay = true
        let location = window.flatMap { $0.isVisible ? convert($0.mouseLocationOutsideOfEventStream, from: nil) : nil }
        (hovered, hoveredChip, hoveredHandoff) = (location.flatMap { row(at: $0) }, location.flatMap(chipPart(at:)),
                                                  location.flatMap(handoffTarget(at:)))
    }

    private func layoutChip(_ chip: Chip, top: CGFloat) -> (source: NSRect, arrow: NSRect, target: NSRect, whole: NSRect) {
        let (source, arrow, target) = chipStrings(chip)
        let height = ceil(Fonts.chip.ascender - Fonts.chip.descender + Fonts.chip.leading) + 2 * Metrics.chipInsetY
        let x = Metrics.padding + Metrics.rowInsetX - Metrics.chipInsetX
        let sourceFrame = NSRect(x: x, y: top, width: ceil(source.size().width) + 2 * Metrics.chipInsetX, height: height)
        let arrowFrame = NSRect(x: sourceFrame.maxX, y: top, width: ceil(arrow.size().width), height: height)
        let targetFrame = NSRect(x: arrowFrame.maxX, y: top, width: ceil(target.size().width) + 2 * Metrics.chipInsetX, height: height)
        return (sourceFrame, arrowFrame, targetFrame, sourceFrame.union(targetFrame))
    }

    private func layoutHandoff(_ handoff: PanelModel.Handoff, top: CGFloat) -> (bottom: CGFloat, width: CGFloat) {
        let left = Metrics.padding + Metrics.rowInsetX
        let title = Self.measure(handoffTitle(handoff), minHeight: 0)
        handoffTitleFrame = NSRect(x: left, y: top + Metrics.rowInsetY, width: Metrics.maxTextWidth, height: title.height)
        var width = title.width
        var y = top + Metrics.rowInsetY + title.height + (handoff.choices.isEmpty ? 0 : Metrics.handoffTitleGap)
        let font = Fonts.handoff
        let lineHeight = max(Metrics.smallKeycapHeight, ceil(font.ascender - font.descender + font.leading)) + 2 * Metrics.handoffInsetY
        let perLine = handoff.choices.count <= 4 ? 4 : 3
        var x = left - Metrics.handoffInsetX
        for (index, choice) in handoff.choices.enumerated() {
            if index > 0, index % perLine == 0 {
                x = left - Metrics.handoffInsetX
                y += lineHeight
            } else if index > 0 {
                x += Metrics.handoffGap
            }
            let key = choice.shortcut.isEmpty ? -5 : Self.smallKeycapWidth(choice.shortcut)
            let target = NSRect(x: x, y: y, width: Metrics.handoffInsetX * 2 + key + 5 + ceil(Self.width(choice.name, font)), height: lineHeight)
            let keycap = NSRect(x: target.minX + Metrics.handoffInsetX, y: (target.midY - Metrics.smallKeycapHeight / 2).rounded(),
                                width: key, height: Metrics.smallKeycapHeight)
            handoffTargets.append(HandoffTarget(shortcut: choice.shortcut, name: choice.name, keycapFrame: keycap, targetFrame: target))
            x = target.maxX
            width = max(width, target.maxX - Metrics.handoffInsetX - left)
        }
        if !handoff.choices.isEmpty { y += lineHeight - Metrics.handoffInsetY }
        return (y + Metrics.rowInsetY, width)
    }

    private func layoutPills(_ candidates: String) -> (pills: [(frame: NSRect, label: String, text: String)], width: CGFloat) {
        let hint = model.candidatesHint.map { Metrics.trailingGap + Self.hintWidth($0) } ?? 0
        var x: CGFloat = 0
        var out: [(frame: NSRect, label: String, text: String)] = []
        for item in candidates.components(separatedBy: "   ") where !item.isEmpty {
            let parts = item.split(separator: " ", maxSplits: 1)
            let (label, text) = parts.count == 2 ? (String(parts[0]), String(parts[1])) : ("", item)
            let width = Metrics.pillInsetX * 2 + ceil(Self.pillWidth(label: label, text: text))
            let start = out.isEmpty ? 0 : x + Metrics.pillGap
            guard out.isEmpty || start + width + hint <= Metrics.maxTextWidth else { break }
            out.append((NSRect(x: start, y: 0, width: width, height: Metrics.pillHeight), label, text))
            x = start + width
        }
        return (out, x + hint)
    }

    var overflow: CGFloat = 0

    static func measure(_ text: NSAttributedString, minHeight: CGFloat) -> NSSize {
        let rect = text.boundingRect(
            with: NSSize(width: Metrics.maxTextWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading])
        return NSSize(width: ceil(rect.width), height: max(ceil(rect.height), minHeight))
    }

    static func width(_ text: String, _ font: NSFont) -> CGFloat {
        let key = MeasuredText(text: text, font: ObjectIdentifier(font))
        if let width = measured[key] { return width }
        if measured.count > 400 { measured.removeAll(keepingCapacity: true) }
        let width = (text as NSString).size(withAttributes: [.font: font]).width
        measured[key] = width
        return width
    }

    private struct MeasuredText: Hashable {
        var text: String
        var font: ObjectIdentifier
    }
    private static var measured: [MeasuredText: CGFloat] = [:]

    static func pillText(label: String, text: String, labelColor: NSColor) -> NSAttributedString {
        let out = NSMutableAttributedString()
        if !label.isEmpty {
            out.append(NSAttributedString(string: label, attributes: [.font: Fonts.pillLabel, .foregroundColor: labelColor]))
            out.append(NSAttributedString(string: " ", attributes: [.font: Fonts.pillLabel, .kern: 1.5]))
        }
        out.append(NSAttributedString(string: text, attributes: [.font: Fonts.pill, .foregroundColor: NSColor.labelColor]))
        return out
    }

    static func pillWidth(label: String, text: String) -> CGFloat {
        let key = MeasuredText(text: label + "\u{1}" + text, font: ObjectIdentifier(Fonts.pill))
        if let width = measured[key] { return width }
        let width = pillText(label: label, text: text, labelColor: .labelColor).size().width
        measured[key] = width
        return width
    }

    static func isKey(_ label: String) -> Bool {
        guard let first = label.first else { return false }
        return first.isNumber || first.isLetter || "⏎↩⌘⌥⇧⌃".contains(first)
    }

    static func keycapWidth(_ label: String) -> CGFloat {
        let text = ceil(width(label, Fonts.label))
        return isKey(label) ? max(Metrics.keycapSize, text + 10) : max(Metrics.keycapSize, text)
    }

    static func smallKeycapWidth(_ key: String) -> CGFloat {
        max(Metrics.smallKeycapHeight, ceil(width(key, Fonts.key)) + 10)
    }

    static func hintWidth(_ hint: PanelModel.Hint) -> CGFloat {
        (hint.key.isEmpty ? 0 : smallKeycapWidth(hint.key) + (hint.text.isEmpty ? 0 : 5)) + ceil(width(hint.text, Fonts.footer))
    }

    func trailingWidth(_ row: PanelModel.Row, header: Bool) -> CGFloat {
        if header {
            return row.action.map { Self.smallKeycapWidth(row.label) + 5 + ceil(Self.width($0, Fonts.comment)) } ?? 0
        }
        if let tag = row.tag { return ceil(Self.width(tag.text, Fonts.tag)) + 2 * Metrics.tagInsetX }
        if let action = row.action { return ceil(Self.width(action, Fonts.action)) + 5 + Self.smallKeycapWidth("⏎") }
        return 0
    }

    func chipStrings(_ chip: Chip) -> (source: NSAttributedString, arrow: NSAttributedString, target: NSAttributedString) {
        let attributes: [NSAttributedString.Key: Any] = [.font: Fonts.chip, .foregroundColor: NSColor.labelColor]
        return (NSAttributedString(string: chip.source, attributes: attributes),
                NSAttributedString(string: "→", attributes: [.font: Fonts.chip, .foregroundColor: NSColor.secondaryLabelColor]),
                NSAttributedString(string: chip.target, attributes: attributes))
    }

    func inputString() -> NSAttributedString? { model.inputLine.map(Self.inputLine) }

    func handoffTitle(_ handoff: PanelModel.Handoff) -> NSAttributedString {
        NSAttributedString(string: handoff.title, attributes: [.font: Fonts.comment, .foregroundColor: NSColor.secondaryLabelColor])
    }

    func headerString() -> NSAttributedString? {
        if let chat = model.chat, let chatLook { return chatLook.header(self, chat) }
        return model.headerText.map {
            NSAttributedString(string: $0, attributes: [.font: Fonts.comment, .foregroundColor: NSColor.secondaryLabelColor])
        }
    }

    var footerParts: (note: String?, hints: [PanelModel.Hint], plain: String?) = (nil, [], nil)

    func footerWidth() -> CGFloat {
        let (note, hints) = model.footerHints
        footerParts = hints.isEmpty && note == nil ? (nil, [], model.footer.isEmpty ? nil : model.footer) : (note, hints, nil)
        let parts = footerParts
        var width = parts.plain.map { ceil(Self.width($0, Fonts.footer)) } ?? 0
        width += parts.note.map { ceil(Self.width($0, Fonts.footer)) + Metrics.hintGap } ?? 0
        width += parts.hints.map(Self.hintWidth).reduce(0, +) + CGFloat(max(parts.hints.count - 1, 0)) * Metrics.hintGap
        width += model.detail.map { ceil(Self.width($0, Fonts.detail)) + 16 } ?? 0
        return width
    }

    lazy var palette = Self.palette(appearance: effectiveAppearance, increaseContrast: Self.increasesContrast)
    var ink: NSColor { palette.selectedInk }

    override func draw(_ dirtyRect: NSRect) {
        let dark = isDark
        let accent = NSColor.controlAccentColor
        palette = Self.palette(appearance: effectiveAppearance, increaseContrast: Self.increasesContrast)
        let shape = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.25, dy: 0.25), xRadius: Metrics.cornerRadius - 0.25, yRadius: Metrics.cornerRadius - 0.25)
        if drawsBackground || dark {
            (drawsBackground ? Self.background : Self.glassBase).setFill()
            shape.fill()
        }

        drawChip(dark: dark)
        let lineInset = Metrics.padding + Metrics.rowInsetX
        if let handoffTitleFrame, let handoff = model.handoff {
            handoffTitle(handoff).draw(with: handoffTitleFrame, options: [.usesLineFragmentOrigin, .usesFontLeading])
        }
        for (index, target) in handoffTargets.enumerated() {
            drawHandoffTarget(target, hovered: index == hoveredHandoff, dark: dark)
        }
        if let chatLook {
            chatLook.drawField(self, dark: dark)
        } else if let inputFrame, let input = inputString() {
            input.draw(with: inputFrame, options: [.usesLineFragmentOrigin, .usesFontLeading])
        }
        if let topRuleY { Self.hairline(y: topRuleY - 0.5, from: lineInset, to: bounds.width - lineInset) }
        if let headerFrame, let header = headerString() {
            header.draw(with: headerFrame, options: [.usesLineFragmentOrigin, .usesFontLeading])
        }

        NSGraphicsContext.saveGraphicsState()
        if let rowsClip { NSBezierPath(rect: rowsClip).addClip() }
        let fading = chatLook?.beginFade(self) ?? false
        func radius(_ frame: NSRect) -> CGFloat { model.horizontal ? frame.height / 2 : Metrics.rowRadius }
        if let index = hovered, index != model.highlighted, rowLayouts.indices.contains(index) {
            let frame = rowLayouts[index].frame
            Self.hoverFill(dark: dark).setFill()
            NSBezierPath(roundedRect: frame, xRadius: radius(frame), yRadius: radius(frame)).fill()
        }
        if let frame = selectionFrame { drawSelection(frame, radius: radius(frame)) }
        for (index, layout) in rowLayouts.enumerated() where index < model.rows.count && rowsClip?.intersects(layout.frame) != false && needsToDraw(layout.frame) {
            drawRow(model.rows[index], index: index, layout: layout, dark: dark)
        }
        for skeleton in skeletons {
            let fill = NSColor.labelColor.withAlphaComponent(dark ? 0.1 : 0.07)
            fill.setFill()
            if let keycap = skeleton.keycap {
                NSBezierPath(roundedRect: keycap, xRadius: Metrics.keycapRadius, yRadius: Metrics.keycapRadius).fill()
            }
            let bar = skeleton.bar
            NSBezierPath(roundedRect: bar, xRadius: bar.height / 2, yRadius: bar.height / 2).fill()
        }
        chatLook?.endFade(self, fading)
        NSGraphicsContext.restoreGraphicsState()
        chatLook?.drawMarks(self, dark: dark)

        if let statusFrame, let status = statusString() {
            status.draw(with: statusFrame, options: [.usesLineFragmentOrigin, .usesFontLeading])
        }
        if let candidatesFrame { drawPills(in: candidatesFrame, dark: dark) }

        if !model.footer.isEmpty || !model.hints.isEmpty || model.note != nil || model.detail != nil { drawFooter(dark: dark) }

        (dark ? NSColor.white.withAlphaComponent(0.14) : NSColor.black.withAlphaComponent(0.1)).setStroke()
        shape.lineWidth = 0.5
        shape.stroke()
    }

    static func accentInk(dark: Bool) -> NSColor {
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .controlAccentColor
        return dark ? accent.blended(withFraction: 0.25, of: .white) ?? accent : accent.blended(withFraction: 0.2, of: .black) ?? accent
    }

    static var reducesMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func updateMotion() {
        updateShimmer()
        placeVoiceBars(status: statusFrame)
    }

    private func updateShimmer() {
        let bars = skeletons.map(\.bar).filter { $0.width > 0 && rowsClip?.contains($0) ?? true }
        guard !bars.isEmpty, !Self.reducesMotion else {
            shimmer?.removeFromSuperview()
            shimmer = nil
            return
        }
        let area = bars.reduce(bars[0]) { $0.union($1) }
        let view = shimmer ?? ShimmerView()
        if shimmer == nil {
            addSubview(view)
            shimmer = view
        }
        view.frame = area
        view.update(bars: bars.map { $0.offsetBy(dx: -area.minX, dy: -area.minY) }, dark: isDark)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        if shimmer != nil { updateShimmer() }
    }

    override func scrollWheel(with event: NSEvent) {
        if rowsClip != nil, model.transcript {
            scrollRows(by: -(event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 24))
            pointer.scrolled(0)
            return
        }
        let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / 24 : event.scrollingDeltaY
        pendingScroll -= delta
        let rows = Int(pendingScroll.rounded(.towardZero))
        pendingScroll -= CGFloat(rows)
        pointer.scrolled(rows)
    }

    func rowFrame(_ index: Int) -> NSRect? {
        rowLayouts.indices.contains(index) ? rowLayouts[index].frame : nil
    }

    private func row(at point: NSPoint, clicked: Bool = false) -> Int? {
        guard bounds.contains(point), rowsClip?.contains(point) ?? true else { return nil }
        return CandidateLayout.row(at: point, frames: rowLayouts.map(\.frame), rows: model.rows, clicked: clicked)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    func chipPart(at point: NSPoint) -> ChipPart? {
        guard let frames = chipFrames else { return nil }
        return frames.source.contains(point) ? .source : frames.target.contains(point) ? .target : nil
    }

    func handoffTarget(at point: NSPoint) -> Int? {
        handoffTargets.firstIndex { $0.targetFrame.contains(point) }
    }

    private func hover(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        (hovered, hoveredChip, hoveredHandoff) = (row(at: point), chipPart(at: point), handoffTarget(at: point))
    }

    override func mouseMoved(with event: NSEvent) { hover(event) }
    override func mouseEntered(with event: NSEvent) { hover(event) }
    override func mouseExited(with event: NSEvent) { (hovered, hoveredChip, hoveredHandoff) = (nil, nil, nil) }

    override func mouseDown(with event: NSEvent) {
        if chatLook?.mouse(self, event) == true { return }
        let point = convert(event.locationInWindow, from: nil)
        if let part = chipPart(at: point) {
            pointer.chipClicked(part)
        } else if let target = handoffTarget(at: point) {
            pointer.handoffClicked(target + 1)
        } else if let index = row(at: point, clicked: true) {
            if event.modifierFlags.contains(.control) { pointer.rightClicked(index) } else { pointer.clicked(index) }
        } else if let input = model.input, let frame = inputFrame, abs(point.y - frame.midY) <= frame.height / 2 + Metrics.rowInsetY {
            pointer.caretClicked(Self.boundary(in: input, at: NSPoint(x: point.x - frame.minX, y: point.y - frame.minY)))
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let index = row(at: convert(event.locationInWindow, from: nil)) else { return }
        pointer.rightClicked(index)
    }
}

extension CandidateView {
    func panelHidden() { accessibility.cancel() }

    func scrollRows(by points: CGFloat) {
        scrolled = min(max((scrolled ?? rowsShift) + points, 0), overflow)
        relayout()
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .list }
    override func accessibilityLabel() -> String? { PanelAccessibility.listLabel }
    override func accessibilityChildren() -> [Any]? {
        let footer = NSRect(x: 0, y: footerY, width: bounds.width, height: max(bounds.height - footerY, 0))
        return accessibility.children(model, rowFrame: { [self] in rowFrame($0).flatMap { rowsClip?.intersects($0) ?? true ? $0 : nil } },
                                      statusFrame: statusFrame, footerFrame: footer)
    }

    private func fitRows(height: CGFloat, rowsTop: CGFloat, rowsBottom: CGFloat, width: CGFloat) {
        if let chatLook { return chatLook.fit(self, height: height, rowsTop: rowsTop, rowsBottom: rowsBottom, width: width) }
        let previous = rowsShift
        rowsShift = 0
        rowsClip = nil
        overflow = 0
        guard !model.horizontal, let maxHeight, height > maxHeight, rowsBottom > rowsTop else { return }
        overflow = min(height - maxHeight, rowsBottom - rowsTop - 40)
        guard overflow > 0 else { overflow = 0; return }
        let room = rowsBottom - rowsTop - overflow
        let highlighted = model.highlighted.flatMap { rowLayouts.indices.contains($0) ? rowLayouts[$0].frame : nil }
        var shift = overflow
        if !model.transcript {
            shift = CandidateLayout.scrollOffset(from: previous, showing: highlighted, top: rowsTop, visible: room, overflow: overflow)
        } else if let highlighted, model.highlighted != rowLayouts.count - 1 {
            shift = min(shift, max(highlighted.minY - rowsTop, 0))
        }
        if let scrolled { shift = min(max(scrolled, 0), overflow) }
        rowsShift = shift
        rowsClip = NSRect(x: 0, y: rowsTop, width: width, height: room)
        for i in rowLayouts.indices {
            rowLayouts[i].frame.origin.y -= shift
            rowLayouts[i].textFrame.origin.y -= shift
            rowLayouts[i].labelFrame.origin.y -= shift
            rowLayouts[i].iconFrame?.origin.y -= shift
            rowLayouts[i].lineMidY -= shift
        }
        skeletons = skeletons.map { ($0.frame.offsetBy(dx: 0, dy: -shift), $0.keycap?.offsetBy(dx: 0, dy: -shift), $0.bar.offsetBy(dx: 0, dy: -shift)) }
        statusFrame?.origin.y -= overflow
        if side == .above {
            candidatesFrame?.origin.y -= overflow
            pills = pills.map { ($0.frame.offsetBy(dx: 0, dy: -overflow), $0.label, $0.text) }
        }
        footerY -= overflow
    }
}

extension CandidateView {
    static var chatLook: CandidateChatLook?
    var chatLook: CandidateChatLook? { model.chat == nil ? nil : Self.chatLook }
}

@MainActor
protocol CandidateChatLook {
    var labelColumn: CGFloat { get }
    func header(_ view: CandidateView, _ chat: PanelModel.Chat) -> NSAttributedString
    func layoutRow(_ view: CandidateView, _ row: PanelModel.Row, top: CGFloat, inset: CGFloat) -> (layout: CandidateView.RowLayout, width: CGFloat)
    func layoutInput(_ view: CandidateView, top: CGFloat, inset: CGFloat) -> (bottom: CGFloat, width: CGFloat)?
    func fit(_ view: CandidateView, height: CGFloat, rowsTop: CGFloat, rowsBottom: CGFloat, width: CGFloat)
    func drawRow(_ view: CandidateView, _ row: PanelModel.Row, index: Int, layout: CandidateView.RowLayout, dark: Bool)
    func drawField(_ view: CandidateView, dark: Bool)
    func beginFade(_ view: CandidateView) -> Bool
    func endFade(_ view: CandidateView, _ begun: Bool)
    func drawMarks(_ view: CandidateView, dark: Bool)
    func mouse(_ view: CandidateView, _ event: NSEvent?) -> Bool
}
