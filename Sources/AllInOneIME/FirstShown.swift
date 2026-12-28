import AllInOneIMEMac
import Foundation

extension UpdateController {
    func decideFirstShown(after result: UpdateResult?) {
        guard let result, SystemIdentity.moved(result) else { return decided(.nothing) }
        InputSourceStatus.shared.whenKnown { [weak self] enabled in
            self?.decided(SystemIdentity.firstShown(after: result, inputSourceEnabled: enabled))
        }
    }

    func whenFirstShown(_ body: @escaping (SystemIdentity.FirstShown) -> Void) {
        guard let firstShown else { return waitingForFirstShown.append(body) }
        body(firstShown)
    }

    func settingsReopened() {
        guard firstShown == nil else { return SettingsWindow.shared.show(activating: true) }
        whenFirstShown { first in
            if first != .inputSourceStep { SettingsWindow.shared.show(activating: true) }
        }
    }

    private func decided(_ first: SystemIdentity.FirstShown) {
        firstShown = first
        switch first {
        case .nothing:
            break
        case .inputSourceStep:
            log.notice("moved to this system identity: General shows the step to add the input source first, then the permissions")
            DispatchQueue.main.async { SettingsWindow.shared.show(page: .general) }
            InputSourceStatus.shared.whenAdded = { SettingsWindow.shared.show(page: .general, spot: .troubleshoot) }
        case .permissions:
            log.notice("moved to this system identity: the permissions are told on the General page")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { SettingsWindow.shared.show(page: .general, spot: .troubleshoot) }
        }
        let waiting = waitingForFirstShown
        waitingForFirstShown = []
        for body in waiting { body(first) }
    }
}
