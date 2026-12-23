import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

extension SelfTest {
    private static func leftOption(down: Bool) -> NSEvent? {
        let flags = down ? NSEvent.ModifierFlags(rawValue: NSEvent.ModifierFlags.option.rawValue | 0x20) : []
        return NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: flags,
                                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil, characters: "",
                                charactersIgnoringModifiers: "", isARepeat: false, keyCode: 58)
    }

    static func testClipboardCleanPaste(_ controller: AllInOneIMEInputController, snapshotDirectory: URL) {
        section("Clipboard history: a tap of ⌥ shows the text without its formatting, ⏎ puts that in", needs: .composing)
        let saved = (history: controller.services.clipboardHistory, override: controller.clientOverride, peek: controller.peekClipboard)
        defer {
            controller.services.clipboardHistory = saved.history
            (controller.clientOverride, controller.peekClipboard) = (saved.override, saved.peek)
        }
        let item = "**First** line"
        let now = Date()
        let history = [ClipboardHistoryItem(text: item, copiedAt: now - 120)]
        controller.services.clipboardHistory = ClipboardHistoryServices(state: { .recording }, items: { history }, canPassPasteKey: { false },
                                                                       firstShowing: { false }, now: { now })
        controller.peekClipboard = { .text(item) }
        let panel = CandidatePanel.shared
        let view = TextViewClient()
        controller.activateServer(view)
        controller.composer.setInputMode(.english)
        controller.clientOverride = view
        _ = controller.handle(controlV, client: view)
        let shown = pump(timeout: 3) { panel.isShowing && panel.view.model.rows.first?.text == item }
        snapshot("clipboard-clean-original", in: snapshotDirectory)
        let taken = [true, false].map { down in
            let took = leftOption(down: down).map { controller.handle($0, client: view) } ?? false
            _ = pump(timeout: 0.05) { false }
            return took
        }
        let cleaned = pump(timeout: 1) { panel.view.model.rows.first?.text == "First line" }
        snapshot("clipboard-clean-switched", in: snapshotDirectory)
        _ = controller.handle(event("\r", code: VirtualKey.returnKey), client: view)
        _ = pump(timeout: 0.3) { false }
        controller.deactivateServer(view)
        check(shown && taken == [true, true] && cleaned && view.text == "First line",
              "⌃V, a tap of ⌥, ⏎: both changes taken \(taken), \(view.text.debugDescription) put in")
        view.close()
    }
}
