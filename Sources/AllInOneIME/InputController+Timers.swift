import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor
    func start(_ id: TimerID, after seconds: TimeInterval, for client: IMKTextInput?) {
        switch id {
        case let .notice(token):
            let box = WeakBox(self)
            let timer = Timer(timeInterval: seconds, repeats: false) { _ in
                MainActor.assumeIsolated { box.value?.received(.timer(.notice(token))) }
            }
            RunLoop.main.add(timer, forMode: .default)
        case .oneAtPause:
            let field = MainThreadBox(client)
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
                guard let self else { return }
                self.apply(self.session.handle(.timer(id)).outputs, client: field.value)
            }
        default:
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in self?.received(.timer(id)) }
        }
    }
}
