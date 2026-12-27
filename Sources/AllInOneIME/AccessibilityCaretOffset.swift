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
            if let app, services.emptiedUnseen(app), !services.secureInputActive() { return Self.readWhetherEmptied(app, told) }
            DispatchQueue.main.async { told(nil) }
            return
        }
        DispatchQueue.main.async {
            Self.onceTheButtonIsUp {
                guard !SecureInput.isOn else { return DispatchQueue.main.async { told(nil) } }
                let started = ProcessInfo.processInfo.systemUptime
                let offset = FocusedField.accessibilityCaretOffset(in: app)
                let milliseconds = Int((ProcessInfo.processInfo.systemUptime - started) * 1000)
                log.notice(
                    "magic key: accessibility caret \(offset.map(String.init) ?? "nil", privacy: .public) in a stale host (\(milliseconds, privacy: .public) ms)"
                )
                DispatchQueue.main.async { told(offset) }
            }
        }
    }

    private static func onceTheButtonIsUp(looks: Int = 100, wasDown: Bool = false, _ read: @escaping @Sendable () -> Void) {
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.1) {
            let down = CGEventSource.buttonState(.combinedSessionState, button: .left)
            guard looks > 0, down || wasDown else { return read() }
            onceTheButtonIsUp(looks: looks - 1, wasDown: down, read)
        }
    }

    private static let emptiedReads: [TimeInterval] = [0.1, 0.4, 1]
    @MainActor private static var emptiedAsks = 0

    @MainActor
    private static func readWhetherEmptied(_ app: String, _ told: @escaping @Sendable (Int?) -> Void) {
        emptiedAsks += 1
        let ask = emptiedAsks
        for delay in emptiedReads {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard ask == emptiedAsks else { return }
                DispatchQueue.global(qos: .userInitiated).async {
                    guard !SecureInput.isOn, let empty = FocusedField.tellsEmpty(in: app) else { return }
                    DispatchQueue.main.async { told(empty ? 0 : nil) }
                }
            }
        }
    }
}
