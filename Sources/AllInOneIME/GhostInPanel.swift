import AllInOneIMECore
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor
    func placeGhostInPanel(_ text: String, in client: IMKTextInput) {
        let token = ghostToken
        GhostOverlay.shared.hide()
        let panel = CandidatePanel.shared
        panel.take(by: self, .session({ [weak self] in self?.received($0) }))
        var line = PanelModel.autocomplete(text, language: UIText.language)
        if let notice { line.status = .hint(notice) }
        guard show(line, anchoredIn: client, while: { self.ghostToken == token && !self.composer.wantsPanel }) else { return }
        (ghostInPanel, ghostPanelText) = (true, text)
        PanelLinePointer.shared.watch { [weak self] in
            guard let self, ghostInPanel else { return PanelLinePointer.shared.stop() }
            received(.ghostNotShown(ghostPanelText))
            hidePanelLine()
        }
    }

    @MainActor
    func showGhostAgain(_ client: IMKTextInput?) -> Bool {
        guard ghostInPanel, !composer.wantsPanel, let client else { return false }
        placeGhostInPanel(ghostPanelText, in: client)
        return ghostInPanel
    }

    @MainActor
    func hidePanelLine() {
        let line = PanelModel.autocomplete(ghostPanelText, language: UIText.language).rows
        (ghostInPanel, ghostPanelText) = (false, "")
        PanelLinePointer.shared.stop()
        let panel = CandidatePanel.shared
        guard panel.owner === self, !composer.wantsPanel, panel.view.model.rows == line else { return }
        guard let notice, let client = clientOverride ?? client() else { return panel.hide() }
        if !show(.notice(notice), anchoredIn: client), panel.owner === self, panel.view.model.rows == line { panel.hide() }
    }
}

@MainActor
final class PanelLinePointer {
    static let shared = PanelLinePointer()
    private var monitors: [Any] = []

    func watch(_ used: @escaping @MainActor () -> Void) {
        stop()
        guard GhostOverlay.watchesPointer else { return }
        let events: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown, .scrollWheel]
        monitors = [
            NSEvent.addGlobalMonitorForEvents(matching: events) { _ in MainActor.assumeIsolated { used() } },
            NSEvent.addLocalMonitorForEvents(matching: events) { event in
                MainActor.assumeIsolated { used() }
                return event
            },
        ].compactMap { $0 }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }
}
