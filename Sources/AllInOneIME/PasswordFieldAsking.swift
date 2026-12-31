import AllInOneIMECore
import AllInOneIMEMac
import ApplicationServices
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

extension FrontContextReader {
    static let pageAnswerBudget: TimeInterval = 4

    static func isPasswordInPage(of app: String?) -> Bool? {
        guard AXIsProcessTrusted(), !SecureInput.isOn, let pid = FocusedField.process(of: app), !FocusedField.isOwn(pid) else { return nil }
        PageContextReader.wake(pid: pid)
        defer { PageContextReader.release(pid: pid) }
        let deadline = ProcessInfo.processInfo.systemUptime + pageAnswerBudget
        PageContextReader.boundCalls()
        guard let application = FocusedField.application(pid), let focused = builtFocus(application, by: deadline), !SecureInput.isOn else {
            log.notice("typed pinyin: the page doesn't tell whether it's a password field")
            return nil
        }
        return passwordState(focused, by: deadline)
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
