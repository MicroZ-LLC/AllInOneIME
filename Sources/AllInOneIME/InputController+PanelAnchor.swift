import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor static var lastAnchorByApp: [String: NSRect] = [:]
    @MainActor static var anchorReaders = AnchorReaders()

    @MainActor @discardableResult
    func show(_ model: PanelModel, anchoredIn client: IMKTextInput, keepingUnchanged: Bool = false, while wanted: () -> Bool = { true }) -> Bool {
        let panel = CandidatePanel.shared
        let (placed, showing, shown, owner) = (placements, panel.isShowing, panel.view.model, panel.owner)
        let rect = StartGameStage.clearOfField(anchor(client))
        guard placements == placed + 1, panel.isShowing == showing, panel.view.model == shown, panel.owner === owner, wanted() else {
            return false
        }
        if !keepingUnchanged || !panel.shows(model, anchor: rect) { panel.show(model, anchor: rect) }
        return true
    }

    @MainActor
    func reaskAnchor(_ client: IMKTextInput) {
        let token = anchorToken
        for (index, delay) in PanelAnchor.reaskDelays.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, token == self.anchorToken else { return }
                let panel = CandidatePanel.shared
                guard panel.isShowing, panel.owner === self else { return }
                guard let (found, told) = self.reasked(client, token: token) else { return }
                guard let rect = found.map(StartGameStage.clearOfField) else {
                    if index == PanelAnchor.reaskDelays.count - 1 {
                        log.debug("panel anchor: still not trusted \(Int(delay * 1000)) ms later, told \(Self.describe(told), privacy: .public)")
                    }
                    return
                }
                self.anchorToken += 1
                self.anchorSaid = nil
                log.notice("panel anchor: trusted \(Int(delay * 1000)) ms later, \(Self.describe(rect), privacy: .public); the panel moved there")
                let model = panel.view.model
                if !panel.shows(model, anchor: rect) { panel.show(model, anchor: rect) }
                self.hideGhostBehindRows()
            }
        }
    }

    @MainActor
    func reasked(_ client: IMKTextInput, token: Int) -> (rect: CGRect?, told: CGRect)? {
        guard token == anchorToken else { return nil }
        var memory = panelAnchor
        let found = FieldAnchor.reasked(in: client, selection: composer.selection?.range, memory: &memory,
                                        screens: NSScreen.screens.map(\.frame))
        guard token == anchorToken else { return nil }
        panelAnchor = memory
        return found
    }

    @MainActor
    func hideGhostBehindRows() {
        let panel = CandidatePanel.shared
        if !panel.view.model.rows.isEmpty, GhostOverlay.shared.isVisible, GhostOverlay.shared.frame.intersects(panel.frame) {
            GhostOverlay.shared.hide()
        }
    }

    @MainActor
    func toldAnchor(_ client: IMKTextInput) -> NSRect {
        FieldAnchor.told(client, selection: composer.selection?.range)
    }

    @MainActor
    func accessibilityCaret(in app: String?, page: Bool, field: PanelAnchor.Field, client: IMKTextInput) -> PanelAnchor.Accessibility? {
        if anchorReads.fresh, anchorReads.field == field {
            anchorReads.fresh = false
            return anchorReads.caret
        }
        if anchorReads.reading != field, clientOverride == nil, !session.secureInputActive(), let app,
           Self.anchorReaders.trusted(), let pid = Self.anchorReaders.process(app) {
            anchorReads.reading = field
            let (box, held, top, readCaret) = (WeakBox(self), MainThreadBox(client), FocusedField.screenTop, Self.anchorReaders.caret)
            DispatchQueue.global(qos: .userInitiated).async {
                let read = readCaret(pid, page, top)
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self = box.value else { return }
                        if self.anchorReads.reading == field { self.anchorReads.reading = nil }
                        guard self.panelAnchor.field == field, read != nil else { return }
                        (self.anchorReads.field, self.anchorReads.caret, self.anchorReads.fresh) = (field, read, true)
                        self.placeAgain(held.value)
                    }
                }
            }
        }
        return anchorReads.field == field ? anchorReads.caret : nil
    }

    @MainActor
    func windowFrame(in app: String, for field: PanelAnchor.Field, client: IMKTextInput) -> (frame: CGRect?, timedOut: Bool)? {
        let readers = Self.anchorReaders
        if let listed = readers.listedWindow(app) { return (listed, false) }
        guard let pid = readers.process(app) else { return nil }
        let (box, held, top, readWindow) = (WeakBox(self), MainThreadBox(client), FocusedField.screenTop, readers.windowFrame)
        DispatchQueue.global(qos: .userInitiated).async {
            let told = readWindow(pid, top)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self = box.value, let told else { return }
                    guard self.panelAnchor.field == field else { return self.anchorReads.window = (field, told) }
                    self.panelAnchor.learned(window: told)
                    self.placeAgain(held.value)
                }
            }
        }
        return nil
    }

    @MainActor
    func learnWindowTold(into memory: inout PanelAnchor.Memory, field: PanelAnchor.Field, client: IMKTextInput) {
        guard let window = anchorReads.window, window.field == field else { return }
        anchorReads.window = nil
        memory.learned(window: window.told)
        let (box, held) = (WeakBox(self), MainThreadBox(client))
        DispatchQueue.main.async { MainActor.assumeIsolated { box.value?.placeAgain(held.value) } }
    }

    @MainActor
    func placeAgain(_ client: IMKTextInput) {
        let panel = CandidatePanel.shared
        guard panel.isShowing, panel.owner === self else { return }
        show(panel.view.model, anchoredIn: client, keepingUnchanged: true)
    }
}

struct AnchorReads {
    var field: PanelAnchor.Field?
    var caret: PanelAnchor.Accessibility?
    var fresh = false
    var reading: PanelAnchor.Field?
    var window: (field: PanelAnchor.Field, told: (frame: CGRect?, timedOut: Bool))?
}

struct AnchorReaders {
    var trusted: @MainActor () -> Bool = { AXIsProcessTrusted() }
    var process: @MainActor (String) -> pid_t? = { PageContextReader.runningPID($0) }
    var listedWindow: @MainActor (String) -> CGRect? = { FocusedField.listedWindowFrame(in: $0) }
    var windowFrame: @Sendable (pid_t, CGFloat) -> (frame: CGRect?, timedOut: Bool)? = { FocusedField.windowFrame(pid: $0, top: $1) }
    var caret: @Sendable (pid_t, Bool, CGFloat) -> PanelAnchor.Accessibility? = { FocusedField.caret(pid: $0, page: $1, top: $2) }
}
