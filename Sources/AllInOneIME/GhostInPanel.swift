import AllInOneIMECore
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor
    func placeGhostInPanel(_ text: String, in client: IMKTextInput) {
        GhostOverlay.shared.hide()
        let panel = CandidatePanel.shared
        panel.take(by: self, .session({ [weak self] in self?.received($0) }))
        guard show(.autocomplete(text, language: UIText.language), anchoredIn: client) else { return }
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
        (ghostInPanel, ghostPanelText) = (false, "")
        PanelLinePointer.shared.stop()
        let panel = CandidatePanel.shared
        if panel.owner === self, !composer.wantsPanel { panel.hide() }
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
