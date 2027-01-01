import AppKit
import InputMethodKit

@MainActor
enum StartKeys {
    static func field(of app: String? = Bundle.main.bundleIdentifier) -> AllInOneIMEInputController? {
        guard let controller = AllInOneIMEInputController.activeController, controller.appID == app else { return nil }
        return controller
    }

    static var mayComeYet: Bool { InputSourceRegistrar.currentSourceID() == InputSourceRegistrar.sourceID }

    static func give(_ event: CGEvent, to controller: AllInOneIMEInputController?, orPut put: (String) -> Void) {
        event.timestamp = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        guard let key = NSEvent(cgEvent: event) else { return }
        if let controller, controller.handle(key, client: controller.clientOverride ?? controller.client()) { return }
        if AllInOneIMEInputController.typesText(key) { put(key.characters ?? "") }
    }
}
