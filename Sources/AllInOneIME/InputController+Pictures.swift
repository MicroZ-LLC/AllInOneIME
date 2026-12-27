import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor
    func pasteKeptImage(_ id: String, into target: IMKTextInput?) {
        guard let file = services.clipboardHistory.imageFile(id) else { return keptImageGone(target) }
        let (controlV, passes, paste) = (Self.pastesOnControlV(target), services.clipboardHistory.canPassPasteKey(), pasteImage)
        let app = TerminalPaste.frontmost
        let (box, held) = (WeakBox(self), MainThreadBox(target))
        Task { @MainActor in
            // swiftlint:disable:next main_actor_blocking_call - read on a detached task, never the main thread
            let read = await Task.detached(priority: .userInitiated) { try? Data(contentsOf: file) }.value
            guard let png = read else {
                box.value?.keptImageGone(held.value)
                return
            }
            guard passes else {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setData(png, forType: .png)
                log.notice("clipboard history: a kept image put on the clipboard (no Accessibility to paste it)")
                return
            }
            if TerminalPaste.frontmost != app {
                log.notice("clipboard history: a kept image not pasted, another app came to the front as it was read")
            }
            await paste(png, controlV, app)
        }
    }

    @MainActor
    private func keptImageGone(_ target: IMKTextInput?) {
        log.notice("clipboard history: a kept image is gone")
        showNotice(composer.messages.nothingToPaste, client: target)
    }

    @MainActor
    func reportPicture(_ step: ReportPicture) {
        switch step {
        case .keepPanel:
            ReportPictures.keepPanel()
        case let .copy(panel):
            ReportPictures.copy(panel: panel, app: NSWorkspace.shared.frontmostApplication?.processIdentifier)
        }
    }
}
