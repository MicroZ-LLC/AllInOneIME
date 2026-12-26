import AllInOneIMECore
import AllInOneIMEMac
import InputMethodKit

enum PasswordFieldAsking {
    static let pausesWhileAnAppStarts: [Duration] = [.milliseconds(500), .seconds(1), .milliseconds(1500), .seconds(2), .seconds(3),
                                                     .seconds(4), .seconds(8)]

    static func ask(_ app: String?, wakesTree: Bool, _ isSecure: @escaping @Sendable (String?) -> Bool?) async -> Bool? {
        await withCheckedContinuation { answered in
            DispatchQueue.global(qos: .userInitiated).async {
                if wakesTree { _ = FocusedField.element(in: app, chromium: true) }
                answered.resume(returning: isSecure(app))
            }
        }
    }
}

extension AllInOneIMEInputController {
    @MainActor
    func readPasswordField(focus: Int, in client: IMKTextInput?) {
        let box = WeakBox(self)
        let told: @Sendable (Bool?) -> Void = { answer in
            DispatchQueue.main.async { MainActor.assumeIsolated { box.value?.received(.passwordField(answer, focus: focus)) } }
        }
        if let harness = passwordField { return told(harness()) }
        if services.secureInputActive() { return told(nil) }
        let (isSecure, app) = (Self.focusedFieldReaders.isSecure, (client ?? clientOverride ?? self.client())?.bundleIdentifier())
        let (electron, session) = (wakesTree(app), fieldSession)
        Task { @MainActor in
            let first = await PasswordFieldAsking.ask(app, wakesTree: electron, isSecure)
            box.value?.received(.passwordField(first, focus: focus))
            guard first == nil, electron else { return }
            for pause in PasswordFieldAsking.pausesWhileAnAppStarts {
                try? await Task.sleep(for: pause)
                guard let controller = box.value, controller.fieldSession == session, !controller.services.secureInputActive() else { return }
                guard let answer = await PasswordFieldAsking.ask(app, wakesTree: true, isSecure) else { continue }
                guard box.value?.fieldSession == session else { return }
                log.notice("an app that was starting tells its field now: a password field: \(answer, privacy: .public)")
                box.value?.received(.passwordField(answer, focus: focus))
                return
            }
        }
    }
}
