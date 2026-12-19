import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import InputMethodKit
import os

extension AllInOneIMEInputController {
    /// `SessionOutput.readCaretOffset`: how many characters are before the caret of the field the session asked about, as the
    /// host's own Accessibility tells it (`FocusedField.accessibilityCaretOffset`: the selected range's start), for a web
    /// view host only (Microsoft Teams, the same hosts `staleAfterBackspace` is true for; any other host: nil at once). Read on
    /// a background queue, never the main thread (it waits on the app, a quarter of a second at most), and handed back on
    /// the main thread for the read (`id`) and the focus it was asked in (`SessionEvent.caretOffset`; nil: it can't be told).
    /// No key waits for it, and the read does not race the key that asked: it starts once that key is done (a main-thread
    /// hop) and at least 0.1 s after it, as Teams' Accessibility only catches up with a key a moment later (the
    /// probe saw it ~0.1 s after). Secure input is asked again after the wait, and a password field is never read
    /// (`FocusedField.accessibilityCaretOffset`). The log line has numbers only, never text.
    @MainActor
    func readCaretOffset(id: Int, focus: Int, in client: IMKTextInput?) {
        let box = WeakBox(self)
        let told: @Sendable (Int?) -> Void = { offset in
            MainActor.assumeIsolated { box.value?.received(.caretOffset(offset, id: id, focus: focus)) }
        }
        let app = (client ?? clientOverride ?? self.client())?.bundleIdentifier()
        guard let app, AllInOneIMEInputController.chromiumApps.isWebViewHost(app), !services.secureInputActive() else {
            DispatchQueue.main.async { told(nil) }
            return
        }
        DispatchQueue.main.async {  // the key that asked is done
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.1) {
                guard !SecureInput.isOn else { return DispatchQueue.main.async { told(nil) } }  // the focus may have moved to a password prompt
                let started = ProcessInfo.processInfo.systemUptime
                let offset = FocusedField.accessibilityCaretOffset(in: app)
                let milliseconds = Int((ProcessInfo.processInfo.systemUptime - started) * 1000)
                log.notice("magic key: accessibility caret \(offset.map(String.init) ?? "nil", privacy: .public) in a stale host (\(milliseconds, privacy: .public) ms)")
                DispatchQueue.main.async { told(offset) }
            }
        }
    }
}
