import Carbon
import Foundation

extension InputSourceCheck {
    public static func isEnabledNow(_ id: String) -> Bool {
        isEnabledNow(id, as: registration(of: id))
    }

    public static func isEnabledNow(_ id: String, as state: InputSourceState) -> Bool {
        state.isEnabled(as: id)
    }

    public static func registration(of id: String) -> InputSourceState {
        let source = source(id)
        return InputSourceState(registered: source != nil, enabled: source.map { bool($0, kTISPropertyInputSourceIsEnabled) } == true,
                                listed: false, bundleID: source.flatMap { string($0, kTISPropertyBundleID) })
    }
}
