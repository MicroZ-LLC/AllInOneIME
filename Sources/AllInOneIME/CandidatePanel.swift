import AllInOneIMECore
import AllInOneIMEMac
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
    var pendingHide: DispatchWorkItem?
    var hiddenPresentation: (alpha: CGFloat, ignoresMouseEvents: Bool)?
    var placed: (side: Side, anchor: NSRect, picksWords: Bool)?

    var isShowing: Bool { isVisible && pendingHide == nil }

    typealias Handlers = PanelPointer<CandidateView.ChipPart>.Handlers

    func take(by owner: AnyObject, _ handlers: Handlers) {
        view.pointer.take(by: owner, handlers)
    }

    var onPresent: (() -> Void)?
    var onReplace: ((CandidatePanel) -> Void)?

    var checkingPresence = false
    static var presenceIgnoredUntil = Date.distantPast
    static let log = Logger(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")
    var screenEvents: ScreenEvents?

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

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    static let behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
}

final class CandidateView: NSView {
    lazy var accessibility = PanelAccessibility(view: self)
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
        didSet { if side != oldValue, chatLook != nil, model.candidates != nil { relayout() } }
    }

    var screenHeight: CGFloat? {
        didSet { if screenHeight != oldValue { relayout() } }
    }
    var maxHeight: CGFloat? { screenHeight.map { model.transcript ? floor($0 / 2) : $0 - 2 * Metrics.screenMargin } }

    var minimumWidth: CGFloat = 0 {
        didSet { if minimumWidth != oldValue, ceil(max(naturalWidth, minimumWidth)) != contentSize.width { relayout() } }
    }
    var keptFooter: Bool? { didSet { if keptFooter != oldValue { relayout() } } }
    private var naturalWidth: CGFloat = 0
    var rowsShift: CGFloat = 0
    var rowsClip: NSRect?
    var scrolled: CGFloat?

    let pointer = PanelPointer<ChipPart>()
    var hovered: Int? {
        didSet {
            guard hovered != oldValue else { return }
            needsDisplay = true
            onHover?(hovered)
        }
    }
    var onHover: ((Int?) -> Void)?
    var hoveredChip: ChipPart? {
        didSet { if hoveredChip != oldValue { needsDisplay = true } }
    }
    var hoveredHandoff: Int? { didSet { if hoveredHandoff != oldValue { needsDisplay = true } } }
    var hoveredSettings = false { didSet { if hoveredSettings != oldValue { settingsHoverChanged() } } }
    var settingsToolTip: (tag: NSView.ToolTipTag, frame: NSRect)?
    private(set) var chipFrames: (source: NSRect, arrow: NSRect, target: NSRect, whole: NSRect)?
    private var pendingScroll: CGFloat = 0
    private(set) var contentSize = NSSize(width: Metrics.minWidth, height: 40)
    private(set) var textInset = Metrics.textInsetX
    var rowLayouts: [RowLayout] = []
    var openWindow: Range<Int>?
    var openColumns: OpenColumns?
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
    var handoffTitleFrame: NSRect?
    var handoffTargets: [HandoffTarget] = []
    var inputFrame: NSRect?
    var topRuleY: CGFloat?
    var skeletons: [(frame: NSRect, keycap: NSRect?, bar: NSRect)] = []
    var shimmer: ShimmerView?
    var footerY: CGFloat = 0
    var rowMotion = MagnifyFocus()
    var pillMotion = MagnifyFocus()
    var focusLink: CADisplayLink?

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
                && model.candidates == nil && !showsSettingsButton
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
            inputFrame = NSRect(x: p + Metrics.rowInsetX, y: y + Metrics.inputInsetY, width: Metrics.maxTextWidth, height: size.height)
            y += size.height + 2 * Metrics.inputInsetY
        }
        topRuleY = model.handoff != nil || inputFrame != nil ? y : nil
        candidatesFrame = nil
        pills = []
        let strip = model.candidates.map(layoutPills)
        func layoutCandidates(_ strip: (pills: [(frame: NSRect, label: String, text: String)], width: CGFloat), top: CGFloat) -> CGFloat {
            widest = max(widest, strip.width + p + Metrics.rowInsetX - inset)
            let origin = NSPoint(x: p + Metrics.rowInsetX, y: top + Metrics.rowInsetY)
            candidatesFrame = NSRect(origin: origin, size: NSSize(width: strip.width, height: Metrics.pillHeight + Metrics.stripGap))
            let dy = origin.y + (stripUnderRows ? Metrics.stripGap : 0)
            pills = strip.pills.map { ($0.frame.offsetBy(dx: origin.x, dy: dy), $0.label, $0.text) }
            return top + Metrics.pillHeight + Metrics.stripGap + 2 * Metrics.rowInsetY
        }
        if chatLook == nil, let strip { y = layoutCandidates(strip, top: y) }
        headerFrame = nil
        if let header = headerString() {
            let size = Self.measure(header, minHeight: 0)
            widest = max(widest, size.width + p + Metrics.rowInsetX - inset)
            headerFrame = NSRect(x: p + Metrics.rowInsetX, y: y + Metrics.rowInsetY, width: Metrics.maxTextWidth, height: size.height)
            y += size.height + 2 * Metrics.rowInsetY
        }
        var cellsWidth: CGFloat = 0
        y += ruleClearance(at: y)
        if horizontal { (y, cellsWidth) = layoutCells(top: y) }
        let rowsTop = y
        textInset = horizontal ? rowLayouts.first { !$0.frame.isEmpty }?.textFrame.minX ?? Metrics.textInsetX : model.rows.isEmpty && model.isWaiting && model.numberedRowsComing ? Metrics.textInsetX : inset
        let iconColumn = model.rows.contains { $0.icon != nil } ? Metrics.iconSize + Metrics.iconGap : 0
        for (index, row) in model.rows.enumerated() where !horizontal {
            let laidOut = chatLook?.layoutRow(self, row, top: y, inset: inset)
                ?? layoutRow(row, index: index, top: y, inset: inset, labelWidth: labels[index], columns: (labelColumn, iconColumn))
            rowLayouts.append(laidOut.layout)
            widest = max(widest, laidOut.width)
            y = laidOut.layout.frame.maxY + (laidOut.layout.header ? Metrics.headerRowGap : 0)
        }
        skeletons = []
        if !horizontal, !model.transcript, model.pending > 0 { y = layoutSkeletons(top: y, labelColumn: labelColumn) }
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
        if chatLook != nil, let strip { y = layoutCandidates(strip, top: y) }

        var width = horizontal ? max(cellsWidth, widest > 0 ? inset + widest + Metrics.rowInsetX + p : 0)
            : max(compact ? 0 : Metrics.minWidth, inset + widest + Metrics.rowInsetX + p, model.rows.isEmpty && model.isWaiting && model.numberedRowsComing ? textInset + Metrics.maxTextWidth + Metrics.rowInsetX + p : 0)
        if showsFooter {
            let footer = footerWidth()
            width = max(width, ceil(footer) + 2 * (p + Metrics.rowInsetX))
            footerY = y + Metrics.footerGap
            y = footerY + 1 + Metrics.footerGap + Metrics.smallKeycapHeight
        }
        naturalWidth = width
        width = model.keepsWidth && minimumWidth > 0 ? minimumWidth : max(width, minimumWidth)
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
        let location = window.flatMap { $0.isVisible && keptFooter == nil ? convert($0.mouseLocationOutsideOfEventStream, from: nil) : nil }
        (hovered, hoveredChip, hoveredHandoff, hoveredSettings) = (location.flatMap { row(at: $0) }, location.flatMap(chipPart(at:)),
                                                  location.flatMap(handoffTarget(at:)), location.map(isOnSettings) ?? false)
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

    var overflow: CGFloat = 0

    static func smallKeycapWidth(_ key: String) -> CGFloat {
        max(Metrics.smallKeycapHeight, ceil(ChordInlineText.attributed(key, font: Fonts.key, color: .black).size().width) + 10)
    }

    var footerParts: (note: String?, hints: [PanelModel.Hint], plain: String?) = (nil, [], nil)

    lazy var palette = Self.palette(appearance: effectiveAppearance, increaseContrast: Self.increasesContrast)
    var ink: NSColor { palette.selectedInk }

    override func draw(_ dirtyRect: NSRect) {
        let dark = isDark
        palette = Self.palette(appearance: effectiveAppearance, increaseContrast: Self.increasesContrast)
        let shape = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.25, dy: 0.25), xRadius: Metrics.cornerRadius - 0.25, yRadius: Metrics.cornerRadius - 0.25)
        Self.fillGround(shape, solid: drawsBackground, dark: dark)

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
        if let magnifyClip { NSBezierPath(rect: magnifyClip).addClip() }
        let fading = chatLook?.beginFade(self) ?? false
        drawHighlights(dark: dark)
        for (index, layout) in rowLayouts.enumerated() where index < model.rows.count && rowsClip?.intersects(layout.frame) != false && needsToDraw(shownArea(index)) {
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
            dimmedWhenKept(KeptCommandPanel.rowsAlpha) { status.draw(with: statusFrame, options: [.usesLineFragmentOrigin, .usesFontLeading]) }
        }
        if let candidatesFrame { drawPills(in: candidatesFrame, dark: dark) }

        if showsFooter { drawFooterBesideSettings(dark: dark) }

        Self.drawEdge(in: bounds, dark: dark)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        placeLights()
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

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func mouseMoved(with event: NSEvent) { hover(event) }
    override func mouseEntered(with event: NSEvent) { hover(event) }
    override func mouseExited(with event: NSEvent) { (hovered, hoveredChip, hoveredHandoff, hoveredSettings) = (nil, nil, nil, false) }

    override func mouseDown(with event: NSEvent) {
        if chatLook?.mouse(self, event) == true { return }
        if settingsMouseDown(event) { return }
        let point = convert(event.locationInWindow, from: nil)
        if let part = chipPart(at: point) {
            pointer.chipClicked(part)
        } else if let target = handoffTarget(at: point) {
            pointer.handoffClicked(target + 1)
        } else if let index = row(at: point, clicked: true) {
            if event.modifierFlags.contains(.control) { pointer.rightClicked(index) } else { pointer.clicked(index) }
        } else if let input = model.input, let frame = inputFrame, abs(point.y - frame.midY) <= frame.height / 2 + Metrics.inputInsetY {
            pointer.caretClicked(Self.boundary(in: input, at: NSPoint(x: point.x - frame.minX, y: point.y - frame.minY)))
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let index = row(at: convert(event.locationInWindow, from: nil)) else { return }
        pointer.rightClicked(index)
    }
}

extension CandidateView {
    func scrollRows(by points: CGFloat) {
        scrolled = min(max((scrolled ?? rowsShift) + points, 0), overflow)
        relayout()
    }
}
