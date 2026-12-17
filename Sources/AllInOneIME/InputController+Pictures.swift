import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

/// Pictures the session has put on the clipboard or pasted: clipboard history's kept images (moved out of
/// InputController.swift, which may not grow), and `@reportissue`'s screenshot (`ReportPictures`).
extension AllInOneIMEInputController {
    /// Clipboard history's kept image `id` (0.6.8.2), once the key being answered is done: pasted with the app's own paste
    /// key where Accessibility lets it be posted; else put on the clipboard, for the user's own ⌘V (the row said so). Its
    /// PNG is read off the main thread, the paste made once it is in, into the app in front as it was chosen: never
    /// another one brought to the front meanwhile (`TerminalPaste.pasteImage(_:controlV:into:)`).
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
            if TerminalPaste.frontmost != app { log.notice("clipboard history: a kept image not pasted, another app came to the front as it was read") }
            await paste(png, controlV, app)
        }
    }

    /// A kept image chosen is gone (deleted since): said so.
    @MainActor
    private func keptImageGone(_ target: IMKTextInput?) {
        log.notice("clipboard history: a kept image is gone")
        showNotice(composer.messages.nothingToPaste, client: target)
    }

    /// `@reportissue`'s screenshot (`ReportPicture`): the panel kept as the command trigger is typed; on ⏎, the picture
    /// on the clipboard before the page opens (the front app's window when there was no panel, taken as it is now).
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
