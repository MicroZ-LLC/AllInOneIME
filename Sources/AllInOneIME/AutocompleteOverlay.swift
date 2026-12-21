import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

@MainActor
final class GhostOverlay: NSPanel {
    static let shared = GhostOverlay()

    weak var owner: AnyObject?
    let ghost = GhostView()
    var text: String? { isVisible ? ghost.text : nil }
    static var invisible = false
    static var watchesPointer = true
    private var monitor: Any?
    private var screenEvents: ScreenEvents?

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        animationBehavior = .none
        ignoresMouseEvents = true
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.cursorWindow)) - 100)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = ghost
        screenEvents = ScreenEvents { [weak self] in self?.resurface() }
    }

    private func resurface() {
        guard !ghost.text.isEmpty else { return }
        showWindow()
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    struct Place: Equatable {
        var line: NSRect
        var x: CGFloat
        var font: NSFont?
    }

    @discardableResult
    func show(_ text: String, at place: Place, field: NSRect? = nil) -> Bool {
        ghost.text = text
        ghost.font = Self.font(place.font, lineHeight: place.line.height)
        let line = place.line
        let screen = NSScreen.screens.first { $0.frame.contains(NSPoint(x: place.x, y: line.midY)) } ?? NSScreen.main
        let caret = NSRect(x: place.x, y: line.minY, width: 0, height: line.height)
        guard var frame = GhostPlacement.frame(size: ghost.fittingSize, caret: caret, visible: screen?.visibleFrame, field: field,
                                               chrome: ghost.chrome, minimumText: ghost.minimumTextWidth) else {
            hide()
            return false
        }
        let baseline = line.minY + ghost.descent
        frame.origin.y = line.minY
        frame.size.height = max(line.height, baseline - line.minY + ghost.ascent)
        setFrame(frame, display: true)
        ghost.baseline = baseline - line.minY
        ghost.needsDisplay = true
        alphaValue = Self.invisible ? 0 : 1
        showWindow()
        watchPointer()
        return true
    }

    private func showWindow() {
        CandidatePanel.publishKeys?(true)
        CandidatePanel.unhideAppIfHidden()
        orderFrontRegardless()
        CandidatePanel.publishKeys?(false)
    }

    func hide() {
        guard isVisible || monitor != nil || !ghost.text.isEmpty else { return }
        orderOut(nil)
        CandidatePanel.publishKeys?(false)
        ghost.text = ""
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
    }

    static func font(_ font: NSFont?, lineHeight: CGFloat) -> NSFont {
        if let font, (4...200).contains(font.pointSize), GhostView.lineHeight(font) <= lineHeight * 1.3 { return font }
        return NSFont.systemFont(ofSize: min(max((lineHeight / 1.25).rounded(), 10), 40))
    }

    private func watchPointer() {
        guard monitor == nil, Self.watchesPointer else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]) { _ in
            MainActor.assumeIsolated { GhostOverlay.shared.hide() }
        }
    }
}

final class GhostView: NSView {
    var text = ""
    var font = NSFont.systemFont(ofSize: 13)
    var baseline: CGFloat = 3

    override var isFlipped: Bool { false }

    static func lineHeight(_ font: NSFont) -> CGFloat { layoutManager.defaultLineHeight(for: font) }
    static func baselineOffset(_ font: NSFont) -> CGFloat { layoutManager.defaultBaselineOffset(for: font) }
    private static let layoutManager = NSLayoutManager()

    var descent: CGFloat { Self.lineHeight(font) - Self.baselineOffset(font) }
    var ascent: CGFloat { Self.baselineOffset(font) }

    private var attributes: [NSAttributedString.Key: Any] {
        [.font: font, .foregroundColor: NSColor.placeholderTextColor]
    }

    private var keyAttributes: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: max(font.pointSize * 0.6, 8), weight: .medium), .foregroundColor: NSColor.tertiaryLabelColor]
    }

    private var keySize: NSSize {
        let label = ("Tab" as NSString).size(withAttributes: keyAttributes)
        return NSSize(width: label.width + 8, height: label.height + 2)
    }

    var chrome: CGFloat { keySize.width + 8 }

    var minimumTextWidth: CGFloat { ceil((String(text.prefix(4)) as NSString).size(withAttributes: attributes).width) }

    override var fittingSize: NSSize {
        let size = (text as NSString).size(withAttributes: attributes)
        return NSSize(width: ceil(size.width) + chrome, height: ceil(max(size.height, keySize.height)))
    }

    override func draw(_ dirtyRect: NSRect) {
        let string = NSAttributedString(string: text, attributes: attributes)
        let size = string.size()
        let key = keySize
        let room = bounds.width - chrome
        string.draw(with: NSRect(x: 0, y: baseline - descent, width: max(room, 0), height: Self.lineHeight(font)),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        let keyRect = NSRect(x: min(size.width, max(room, 0)) + 6, y: baseline + font.capHeight / 2 - key.height / 2, width: key.width,
                             height: key.height)
        let cap = NSBezierPath(roundedRect: keyRect.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3)
        NSColor.tertiaryLabelColor.setStroke()
        cap.lineWidth = 1
        cap.stroke()
        let label = NSAttributedString(string: "Tab", attributes: keyAttributes)
        let labelSize = label.size()
        label.draw(at: NSPoint(x: keyRect.midX - labelSize.width / 2, y: keyRect.midY - labelSize.height / 2))
    }
}

@MainActor
enum AutocompleteSwitch {
    static var store = AutocompleteStore(defaults: UserDefaultsStore())

    static var isOn: Bool { LiveConfig.current.autocomplete }

    @discardableResult
    static func set(_ on: Bool, notify field: AllInOneIMEInputController?) -> Bool {
        if on, lacksModel(LiveConfig.current) {
            field?.showNotice(noFasterAI, client: nil, long: true)
            return false
        }
        do {
            let saved = try Config.change { $0.autocomplete = on }
            store.switched(on: on)
            NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
            let config = fastConfig(saved) ?? saved
            log.notice("autocomplete \(on ? "on" : "off", privacy: .public) (\(String(describing: Autocomplete.route(config)), privacy: .public))")
            field?.applySettings()
            field?.showNotice(on ? onNotice(config) : tr("续写 已关闭", "Autocomplete off"), client: nil, long: on && !modelReady(config))
            return true
        } catch {
            log.error("could not turn autocomplete \(on ? "on" : "off", privacy: .public): \(String(describing: error), privacy: .public)")
            return false
        }
    }

    struct Shown: Equatable {
        var on: Bool
        var model: String?
        var line: String?
        var fast: Config?
        var available: Bool
    }

    static func shown(_ config: Config) -> Shown {
        guard let (fast, looked) = route(config) else { return Shown(on: false, model: nil, line: noFasterAI, fast: nil, available: false) }
        return Shown(on: looked && config.autocomplete, model: modelName(fast), line: destination(fast), fast: fast, available: looked)
    }

    static func lacksModel(_ config: Config, ask: () -> AppleModelAvailability = { AppleModel.system.availability }) -> Bool {
        guard case .cli = config.ai, let provider = fastConfig(config)?.provider else { return false }
        return provider == .apple && ask() != .available
    }

    static var noFasterAI: String {
        tr("选了 CLI、又没有更快的 AI 时，续写不会运行（设置 →「AI」）", "With a CLI chosen and no faster AI, autocomplete doesn't run (Settings → AI)")
    }

    static func fastConfig(_ config: Config) -> Config? { route(config)?.fast }

    private static func route(_ config: Config) -> (fast: Config, looked: Bool)? {
        guard case .cli = config.ai else { return (config, true) }
        lookUp(config)
        guard let found else { return nil }
        let looked = found.look.config.provider == config.provider
        guard let provider = looked ? found.provider : config.provider else { return nil }
        var fast = config
        fast.provider = provider
        return (fast, looked)
    }

    private struct Look {
        var config: Config
        var asked: Bool
    }

    private static var found: (look: Look, provider: Provider?, at: TimeInterval)?
    private static var looking: Look?
    private static var looks = 0
    static var foundAnother: @MainActor () -> Void = { FloatingPanel.shared.setAutocomplete(nil) }

    static func lookUp(_ config: Config) {
        let now = ProcessInfo.processInfo.systemUptime
        let asks = mayAsk(config)
        guard case .cli = config.ai, looking.map({ $0.config != config || (asks && !$0.asked) }) ?? true else { return }
        if let found, found.look.config == config, found.look.asked || !asks, now - found.at < 5 { return }
        looks += 1
        let (look, _) = (looks, looking = Look(config: config, asked: asks))
        Task.detached(priority: .userInitiated) {
            let provider = sharedConverter.fastConfig(config, readingKeys: config.autocomplete, asksOnDevice: asks)?.provider
            await MainActor.run {
                guard look == looks else { return foundAnother() }
                looking = nil
                let another = found.map { $0.provider != provider || $0.look.config.provider != config.provider } ?? true
                found = (Look(config: config, asked: asks), provider, ProcessInfo.processInfo.systemUptime)
                if another { foundAnother() }
            }
        }
    }

    static func mayAsk(_ config: Config) -> Bool {
        let app = AllInOneIMEInputController.activeController?.activeApp
        return Autocomplete.isOn(in: app, config: config, stopped: false) && config.allowsAI(in: app)
    }

    static func availability(_ config: Config) -> AppleModelAvailability {
        mayAsk(config) ? AppleModel.system.availability : AppleModel.system.presumedAvailability
    }

    static func modelName(_ config: Config) -> String {
        Autocomplete.Words(language: UIText.language).model(config, onDeviceAvailable: recentlyAvailable(config))
    }

    private static func recentlyAvailable(_ config: Config) -> Bool {
        let onDevice = mayAsk(config) ? recentAvailability.availability(
            now: ProcessInfo.processInfo.systemUptime, ask: { AppleModel.system.availability }) : AppleModel.system.presumedAvailability
        return onDevice == .available
    }

    static var recentAvailability = RecentAvailability()

    static func destination(_ config: Config) -> String? {
        Autocomplete.Words(language: UIText.language).destination(config)
    }

    static func lineItem(_ shown: Shown) -> NSMenuItem? {
        guard let text = shown.line else { return nil }
        let line = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        line.isEnabled = false
        line.indentationLevel = 1
        if shown.fast?.provider == .hosted {
            line.toolTip = UIText.triggered(tr("AllInOneIME 云每天的免费次数，停顿几分钟就会用完，当天的 @ 命令就用不了了",
                                               "A few minutes of pauses would use up AllInOneIME Cloud's free requests for the day, and your @ commands would fail"))
        }
        return line
    }

    static func modelReady(_ config: Config) -> Bool {
        Autocomplete.route(config) != .onDevice || availability(config) == .available
    }

    static func onNotice(_ config: Config) -> String {
        if Autocomplete.route(config) == .onDevice {
            let availability = Self.availability(config)
            guard availability == .available else {
                return tr("续写 已开启，但本机的 Apple Intelligence 不可用，不会出灰字：", "Autocomplete on, but Apple Intelligence on this Mac isn't available, so nothing shows: ")
                    + UIText.describe(AppleModelError.unavailable(availability))
            }
            if config.provider == .hosted, let destination = destination(config) {
                return tr("续写 已开启：", "Autocomplete on: ") + destination
            }
        }
        let model = modelName(config)
        return tr("续写 已开启（\(model)）：停一下，灰字出现后按 Tab 接受", "Autocomplete on (\(model)): pause, and Tab takes the gray text")
    }
}

extension AllInOneIMEInputController {
    @MainActor
    func showGhost(_ text: String?, in client: IMKTextInput?) {
        ghostToken += 1
        guard let text, let client else {
            hideGhost()
            return
        }
        let token = ghostToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) { [weak self] in
            guard let self, token == self.ghostToken else { return }
            self.placeGhost(text, in: client)
        }
    }

    @MainActor
    func placeGhost(_ text: String, in client: IMKTextInput) {
        let rects = Self.caretRects(client)
        let place = Self.ghostPlace(rects)
        log.debug("""
            autocomplete placed \(place == nil ? "in the panel" : "after the caret", privacy: .public) in \(client.bundleIdentifier() ?? "", privacy: .private): \
            caret \(Self.describe(rects.caret), privacy: .public), previous character \(Self.describe(rects.previous), privacy: .public), \
            line \(Self.describe(rects.line), privacy: .public), font \(Double(rects.font?.pointSize ?? 0), format: .fixed(precision: 1), privacy: .public) pt
            """)
        if let place {
            if ghostInPanel { hidePanelLine() }
            if ghostField == nil { askGhostField(client) }
            GhostOverlay.shared.owner = self
            if !GhostOverlay.shared.show(text, at: place, field: ghostField ?? nil) {
                received(.ghostNotShown(text))
            }
            return
        }
        GhostOverlay.shared.hide()
        let panel = CandidatePanel.shared
        panel.take(by: self, .session({ [weak self] in self?.received($0) }))
        if show(.autocomplete(text, language: UIText.language), anchoredIn: client) { ghostInPanel = true }
    }

    @MainActor
    func askGhostField(_ client: IMKTextInput) {
        ghostFieldAsked += 1
        if let fieldFrame { return ghostField = .some(fieldFrame()) }
        ghostField = .some(nil)
        guard !FocusedField.isOwn(app: client.bundleIdentifier()) else { return }
        let asked = ghostFieldAsked
        let (box, held, top, read) = (WeakBox(self), MainThreadBox(client), FocusedField.screenTop, Self.focusedFieldReaders.frame)
        DispatchQueue.global(qos: .userInitiated).async {
            let frame = read(top)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self = box.value, self.ghostFieldAsked == asked, self.ghostField == .some(nil),
                          GhostOverlay.shared.owner === self, let text = GhostOverlay.shared.text else { return }
                    self.ghostField = .some(frame)
                    if frame != nil { self.placeGhost(text, in: held.value) }
                }
            }
        }
    }

    @MainActor
    func hideGhost() {
        ghostField = nil
        if GhostOverlay.shared.owner === self || GhostOverlay.shared.owner == nil { GhostOverlay.shared.hide() }
        if ghostInPanel { hidePanelLine() }
    }

    @MainActor
    private func hidePanelLine() {
        ghostInPanel = false
        let panel = CandidatePanel.shared
        if panel.owner === self, !composer.wantsPanel { panel.hide() }
    }

    @MainActor static var focusedFieldReaders = FocusedFieldReaders()

    @MainActor
    func readPasswordField(focus: Int, in client: IMKTextInput?) {
        let box = WeakBox(self)
        let told: @Sendable (Bool?) -> Void = { answer in
            DispatchQueue.main.async { MainActor.assumeIsolated { box.value?.received(.passwordField(answer, focus: focus)) } }
        }
        if let harness = passwordField { return told(harness()) }
        if services.secureInputActive() { return told(nil) }
        let (read, app) = (Self.focusedFieldReaders.isSecure, (client ?? clientOverride ?? self.client())?.bundleIdentifier())
        let chromium = wakesTree(app)
        DispatchQueue.global(qos: .userInitiated).async {
            if chromium { _ = FocusedField.element(in: app, chromium: true) }
            told(read(app))
        }
    }

    static func caretRect(_ client: IMKTextInput) -> NSRect? {
        caretRect(client, selected: client.selectedRange())
    }

    private static func caretRect(_ client: IMKTextInput, selected: NSRange) -> NSRect? {
        guard selected.location != NSNotFound else { return nil }
        return onScreen(client.firstRect(forCharacterRange: NSRange(location: selected.location, length: 0), actualRange: nil))
    }

    struct CaretRects {
        var caret: NSRect?
        var previous: NSRect?
        var line: NSRect?
        var font: NSFont?
    }

    static func caretRects(_ client: IMKTextInput) -> CaretRects {
        let selected = client.selectedRange()
        var rects = CaretRects(caret: caretRect(client, selected: selected))
        if selected.location != NSNotFound, selected.location > 0 {
            rects.previous = onScreen(client.firstRect(forCharacterRange: NSRange(location: selected.location - 1, length: 1), actualRange: nil))
        }
        var line = NSRect.zero
        let attributes = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &line) ?? [:]
        rects.line = onScreen(line)
        rects.font = (attributes[NSAttributedString.Key.font] ?? attributes[NSAttributedString.Key.font.rawValue]) as? NSFont
        return rects
    }

    static func ghostPlace(_ rects: CaretRects) -> GhostOverlay.Place? {
        GhostPlacement.line(rects.line, caret: rects.caret, previous: rects.previous).map {
            GhostOverlay.Place(line: $0.line, x: $0.x, font: rects.font)
        }
    }

    static func onScreen(_ rect: NSRect) -> NSRect? {
        guard rect.height > 1, rect.origin != .zero,
              NSScreen.screens.contains(where: { $0.frame.intersects(rect.insetBy(dx: -2, dy: -2)) }) else { return nil }
        return rect
    }

    static func describe(_ rect: NSRect?) -> String {
        rect.map { String(format: "x %.1f y %.1f w %.1f h %.1f", $0.minX, $0.minY, $0.width, $0.height) } ?? "none"
    }

    @MainActor
    func readFieldAfterPause(id: Int, in client: IMKTextInput?, focus: Int? = nil) {
        let (box, held) = (WeakBox(self), MainThreadBox(client))
        let read: @Sendable (Bool?) -> Void = { told in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self = box.value else { return }
                    let target = held.value ?? self.clientOverride ?? self.client()
                    var reading = self.fieldReading
                    reading.passwordField = { told }
                    self.received(.field(reading.contextAfterPause(in: target, id: id), id: id, focus: focus))
                }
            }
        }
        if let harness = passwordField { return read(harness()) }
        if services.secureInputActive() { return read(nil) }
        let (isSecure, app) = (Self.focusedFieldReaders.isSecure, (client ?? clientOverride ?? self.client())?.bundleIdentifier())
        DispatchQueue.global(qos: .userInitiated).async { read(isSecure(app)) }
    }
}

struct FocusedFieldReaders {
    var isSecure: @Sendable (String?) -> Bool? = { FocusedField.isSecure(in: $0) }
    var frame: @Sendable (CGFloat) -> NSRect? = { FocusedField.frame(top: $0) }
}
