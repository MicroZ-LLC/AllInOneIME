import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

@MainActor
final class GhostOverlay: NSPanel {
    static let shared = GhostOverlay()

    weak var owner: AnyObject?
    let ghost = GhostView()
    let light: GhostLight
    private var shown: (place: Place, field: NSRect?)?
    var text: String? { isVisible ? ghost.text : nil }
    static var invisible = false
    static var watchesPointer = true
    private var monitor: Any?
    private var screenEvents: ScreenEvents?

    init(lightIsAllowed: @escaping @MainActor () -> Bool = { CandidateView.seesThrough && !GhostOverlay.invisible }) {
        light = GhostLight(isAllowed: lightIsAllowed)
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
        light.turned = { [weak self] in self?.layOutAgain() }
    }

    private func layOutAgain() {
        guard let shown, let text, ghost.offer == nil, !show(text, at: shown.place, field: shown.field) else { return }
        (owner as? AllInOneIMEInputController)?.received(.ghostNotShown(text))
    }

    private func resurface() {
        guard !ghost.text.isEmpty else { return }
        showWindow()
        light.resurface(below: self)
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
        shown = (place, field)
        let appearing = !isVisible || ghost.text.isEmpty
        (ghost.text, ghost.offer) = (text, nil)
        ghost.font = Self.font(place.font, lineHeight: place.line.height)
        ghost.lead = light.isAllowed() ? PanelLight.suggestionLead(lineHeight: place.line.height) : 0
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
        ghost.baseline = baseline - line.minY
        present(in: frame)
        light.show(caret: caret, around: frame, field: field, typed: text, below: self)
        if appearing { ghost.emerge() }
        return true
    }

    func present(in frame: NSRect) {
        setFrame(frame, display: true)
        ghost.needsDisplay = true
        alphaValue = Self.invisible ? 0 : 1
        showWindow()
        watchPointer()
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
        light.hide()
        shown = nil
        CandidatePanel.publishKeys?(false)
        (ghost.text, ghost.offer) = ("", nil)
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
    var offer: (shown: SessionOffer, label: OfferLabel)?
    var font = NSFont.systemFont(ofSize: 13)
    var baseline: CGFloat = 3
    var lead: CGFloat = 0

    override var isFlipped: Bool { false }

    static func lineHeight(_ font: NSFont) -> CGFloat { layoutManager.defaultLineHeight(for: font) }
    static func baselineOffset(_ font: NSFont) -> CGFloat { layoutManager.defaultBaselineOffset(for: font) }
    private static let layoutManager = NSLayoutManager()

    var descent: CGFloat { Self.lineHeight(font) - Self.baselineOffset(font) }
    var ascent: CGFloat { Self.baselineOffset(font) }

    private var attributes: [NSAttributedString.Key: Any] {
        [.font: font, .foregroundColor: NSColor.suggestionGray]
    }

    private var keyAttributes: [NSAttributedString.Key: Any] {
        [.font: NSFont.systemFont(ofSize: max(font.pointSize * 0.68, 8), weight: .medium), .foregroundColor: NSColor.suggestionGray]
    }

    private var keySize: NSSize {
        let label = ("Tab" as NSString).size(withAttributes: keyAttributes)
        return NSSize(width: label.width + 10, height: max(min(label.height + 4, Self.lineHeight(font)), label.height + 1))
    }

    var chrome: CGFloat { lead + keySize.width + 8 }

    var minimumTextWidth: CGFloat { ceil((String(text.prefix(4)) as NSString).size(withAttributes: attributes).width) }

    override var fittingSize: NSSize {
        let size = Self.fading(text, attributes).size()
        return NSSize(width: ceil(size.width) + chrome, height: ceil(max(size.height, keySize.height)))
    }

    override func draw(_ dirtyRect: NSRect) {
        if let offer { return offer.label.draw(in: bounds) }
        let string = Self.fading(text, attributes)
        let size = string.size()
        let key = keySize
        let room = bounds.width - chrome
        string.draw(with: NSRect(x: lead, y: baseline - descent, width: max(room, 0), height: Self.lineHeight(font)),
                    options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
        let keyRect = NSRect(x: lead + min(size.width, max(room, 0)) + 6, y: baseline + font.capHeight / 2 - key.height / 2, width: key.width,
                             height: key.height)
        let cap = NSBezierPath(roundedRect: keyRect.insetBy(dx: 0.5, dy: 0.5), xRadius: 4, yRadius: 4)
        NSColor.suggestionGray.withAlphaComponent(0.9).setStroke()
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

    static var cloudState: @MainActor () -> Autocomplete.CloudState = { store.cloudState() }
    static var openSignIn: @MainActor () -> Void = { showSignIn() }

    @discardableResult
    static func set(_ on: Bool, notify field: AllInOneIMEInputController?) -> Bool {
        let now = shown(LiveConfig.current)
        if on, now.reason == .signIn {
            openSignIn()
            return false
        }
        if on, !now.available { return false }
        return write(on, notify: field)
    }

    @discardableResult
    static func write(_ on: Bool, notify field: AllInOneIMEInputController?) -> Bool {
        do {
            try Config.change { $0.turnAutocomplete(on) }
            store.switched(on: on)
            NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
            log.notice("autocomplete \(on ? "on" : "off", privacy: .public)")
            field?.applySettings()
            field?.showNotice(on ? onNotice : tr("续写 已关闭", "Autocomplete off"), client: nil)
            return true
        } catch {
            log.error("could not turn autocomplete \(on ? "on" : "off", privacy: .public): \(String(describing: error), privacy: .public)")
            return false
        }
    }

    struct Shown: Equatable {
        var on: Bool
        var available: Bool
        var reason: Autocomplete.Reason?
    }

    static func shown(_ config: Config) -> Shown {
        lookUp(config)
        guard let found else { return Shown(on: false, available: false) }
        let state = Autocomplete.switchState(config, signedIn: found.signedIn, cloud: cloudState())
        return Shown(on: state.on, available: state.available, reason: state.reason)
    }

    private struct Found {
        var service: ProviderSettings
        var signedIn: Bool
        var at: TimeInterval
    }

    private static var found: Found?
    private static var looking: ProviderSettings?
    private static var looks = 0
    static var foundAnother: @MainActor () -> Void = { FloatingPanel.shared.setAutocomplete(nil) }

    static func lookUp(_ config: Config) {
        let service = config.settings(for: .hosted)
        guard looking != service else { return }
        if let found, found.service == service, ProcessInfo.processInfo.systemUptime - found.at < 5 { return }
        looks += 1
        let look = looks
        looking = service
        Task.detached(priority: .userInitiated) {
            let signedIn = APIKeys.source(.hosted).sent(by: .hosted, in: config) != .none
            await MainActor.run {
                guard look == looks else { return foundAnother() }
                looking = nil
                let another = found?.signedIn != signedIn
                found = Found(service: service, signedIn: signedIn, at: ProcessInfo.processInfo.systemUptime)
                if another { foundAnother() }
            }
        }
    }

    static func cloudAccountChanged() {
        store.cloudAccountChanged()
        looking = nil
        found?.at = -.infinity
        lookUp(LiveConfig.current)
        NotificationCenter.default.post(name: .allInOneIMEConfigChanged, object: nil)
        AllInOneIMEInputController.activeController?.received(.configChanged)
    }

    static var onNotice: String {
        let model = Provider.hosted.displayName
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
        let token = ghostToken
        let rects = Self.caretRects(client)
        let place = Self.ghostPlace(rects, in: client.bundleIdentifier())
        guard token == ghostToken else { return }
        log.debug("""
            autocomplete placed \(place == nil ? "in the panel" : "after the caret", privacy: .public) in \(client.bundleIdentifier() ?? "", privacy: .private): \
            caret \(Self.describe(rects.caret), privacy: .public), previous character \(Self.describe(rects.previous), privacy: .public), \
            line \(Self.describe(rects.line), privacy: .public), font \(Double(rects.font?.pointSize ?? 0), format: .fixed(precision: 1), privacy: .public) pt
            """)
        if let place {
            if ghostInPanel { hidePanelLine() }
            guard token == ghostToken else { return }
            if ghostField == nil { askGhostField(client) }
            GhostOverlay.shared.owner = self
            if !GhostOverlay.shared.show(text, at: place, field: ghostField ?? nil) {
                received(.ghostNotShown(text))
            }
            return
        }
        placeGhostInPanel(text, in: client)
    }

    @MainActor
    func askGhostField(_ client: IMKTextInput) {
        ghostFieldAsked += 1
        if let fieldFrame { return ghostField = .some(fieldFrame()) }
        if FocusedField.ownAppInFront || client.bundleIdentifier() == Updater.bundleID { return ghostField = .some(FocusedField.ownFrame()) }
        ghostField = .some(nil)
        let asked = ghostFieldAsked
        let (box, held, top, read) = (WeakBox(self), MainThreadBox(client), FocusedField.screenTop, Self.focusedFieldReaders.frame)
        DispatchQueue.global(qos: .userInitiated).async {
            let frame = read(top)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self = box.value, self.ghostFieldAsked == asked, self.ghostField == .some(nil),
                          GhostOverlay.shared.owner === self, let text = GhostOverlay.shared.text else { return }
                    self.ghostField = .some(frame)
                    guard frame != nil else { return }
                    if let offer = GhostOverlay.shared.ghost.offer { return self.placeOffer(offer.shown, in: held.value) }
                    self.placeGhost(text, in: held.value)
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
        let (chromium, session) = (wakesTree(app), fieldSession)
        DispatchQueue.global(qos: .userInitiated).async {
            if chromium { _ = FocusedField.element(in: app, chromium: true) }
            let answer = read(app)
            told(answer)
            guard answer == nil, chromium else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self = box.value, self.fieldSession == session else { return }
                    self.askPasswordFieldWhileAppStarts(app, focus: focus)
                }
            }
        }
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
        guard session.pinyinOfferAsksThePage(id) else {
            DispatchQueue.global(qos: .userInitiated).async { read(isSecure(app)) }
            return
        }
        let isSecureInPage = Self.focusedFieldReaders.isSecureInPage
        DispatchQueue.global(qos: .userInitiated).async { read(isSecure(app) ?? isSecureInPage(app)) }
    }
}

struct FocusedFieldReaders {
    var isSecure: @Sendable (String?) -> Bool? = { FocusedField.isSecure(in: $0) }
    var isSecureInPage: @Sendable (String?) -> Bool? = { FrontContextReader.isPasswordInPage(of: $0) }
    var pageField: @Sendable (_ app: String?) -> PageField? = { SelectedText.pageField(in: $0) }
    var pageHolds: @Sendable (_ text: PlacedText, _ app: String?) -> Bool? = { SelectedText.pageHolds($0, in: $1) }
    var keepPageAwake: @Sendable (_ app: String?, _ busy: @MainActor () -> Bool) async -> Void = { await SelectedText.keepPageAwake($0, while: $1) }
    var frame: @Sendable (CGFloat) -> NSRect? = { FocusedField.frame(top: $0) }
}
