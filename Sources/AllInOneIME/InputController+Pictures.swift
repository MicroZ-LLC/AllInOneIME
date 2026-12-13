import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

/// Pictures the session has put on the clipboard or pasted: clipboard history's kept images (moved out of
/// InputController.swift, which may not grow), and `@reportissue`'s screenshot (`ReportPictures`).
extension AllInOneIMEInputController {
    /// Clipboard history's kept image `id` (0.6.8.2), once the key being answered is done: pasted with the app's own paste
    /// key where Accessibility lets it be posted; else put on the clipboard, for the user's own ⌘V (the row said so).
    @MainActor
    func pasteKeptImage(_ id: String, into target: IMKTextInput?) {
        guard let png = services.clipboardHistory.imageData(id) else {
            log.notice("clipboard history: a kept image is gone")
            showNotice(composer.messages.nothingToPaste, client: target)
            return
        }
        let controlV = Self.pastesOnControlV(target)
        guard services.clipboardHistory.canPassPasteKey() else {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setData(png, forType: .png)
            log.notice("clipboard history: a kept image put on the clipboard (no Accessibility to paste it)")
            return
        }
        let paste = pasteImage
        Task { @MainActor in await paste(png, controlV) }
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
