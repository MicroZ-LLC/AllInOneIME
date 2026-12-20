import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import InputMethodKit
import os

extension AllInOneIMEInputController {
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
        DispatchQueue.main.async {
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.1) {
                guard !SecureInput.isOn else { return DispatchQueue.main.async { told(nil) } }
                let started = ProcessInfo.processInfo.systemUptime
                let offset = FocusedField.accessibilityCaretOffset(in: app)
                let milliseconds = Int((ProcessInfo.processInfo.systemUptime - started) * 1000)
                log.notice("magic key: accessibility caret \(offset.map(String.init) ?? "nil", privacy: .public) in a stale host (\(milliseconds, privacy: .public) ms)")
                DispatchQueue.main.async { told(offset) }
            }
        }
    }
}
