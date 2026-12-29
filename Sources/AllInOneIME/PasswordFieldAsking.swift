import AllInOneIMECore
import AllInOneIMEMac
import Foundation

enum PasswordFieldAsking {
    static let pausesWhileAnAppStarts: [Duration] = [.milliseconds(500), .seconds(1), .milliseconds(1500), .seconds(2), .seconds(3),
                                                     .seconds(4), .seconds(8)]

    static func ask(_ app: String?, _ isSecure: @escaping @Sendable (String?) -> Bool?) async -> Bool? {
        await withCheckedContinuation { answered in
            DispatchQueue.global(qos: .userInitiated).async {
                _ = FocusedField.element(in: app, chromium: true)
                answered.resume(returning: isSecure(app))
            }
        }
    }
}

extension AllInOneIMEInputController {
    @MainActor
    func askPasswordFieldWhileAppStarts(_ app: String?, focus: Int) {
        let (box, isSecure, session) = (WeakBox(self), Self.focusedFieldReaders.isSecure, fieldSession)
        Task { @MainActor in
            for pause in PasswordFieldAsking.pausesWhileAnAppStarts {
                try? await Task.sleep(for: pause)
                guard let controller = box.value, controller.fieldSession == session, !controller.services.secureInputActive() else { return }
                guard let answer = await PasswordFieldAsking.ask(app, isSecure) else { continue }
                guard box.value?.fieldSession == session else { return }
                log.notice("an app that was starting tells its field now: a password field: \(answer, privacy: .public)")
                box.value?.received(.passwordField(answer, focus: focus))
                return
            }
        }
    }
}
