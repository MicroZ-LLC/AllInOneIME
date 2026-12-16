import AllInOneIMECore
import CoreGraphics

/// Where the key tap's thread sends each key (0.7.8, the owner's decision: the tap off the main run loop, so that a key
/// of any app never waits on the input method's main thread unless a panel of ours may want it), from what the main
/// thread publishes: whether this input method is the one in use (`attached`) and something of ours that takes keys
/// shows (`wantsKeys`: a panel, the field's autocomplete suggestion, a command that takes ⌘V), and the keys whose key
/// down it took (their key up is taken too). Asked only for a key down one of those may want, and ⌃V (which opens
/// clipboard history); never while the main thread is behind (it didn't answer the last key asked in time), until it
/// answers again. Until then only ⌃V, ⌘V while something wants keys (not while an autocomplete suggestion alone shows:
/// `suggestionOnly`), and plain panel keys are intercepted, along with releases of keys taken.
public struct KeyTapState: Sendable, Equatable {
    public enum Route: Sendable, Equatable {
        /// On to the app, untouched.
        case pass
        /// Kept from every app.
        case take
        /// The main thread's to answer (`MainQueueAsk`): taken if the input method took it.
        case askMain
    }

    /// Each activation gets its own identity, even when IMK reuses the controller.
    public private(set) var generation: UInt64 = 0
    public private(set) var attached = false
    public var wantsKeys = false
    /// Of what takes keys, only the field's autocomplete suggestion shows: ⌘V is the app's, the main thread behind or not.
    public var suggestionOnly = false
    public private(set) var takenKeys: Set<Int64> = []
    public private(set) var mainBehind = false

    static let v: Int64 = 9
    private static let panelKeys = Set([VirtualKey.down, VirtualKey.up, VirtualKey.right, VirtualKey.escape,
                                        VirtualKey.returnKey, VirtualKey.keypadEnter, VirtualKey.tab].map(Int64.init))
    /// ⌘ ⌥ ⌃ ⇧: of these, ⌃ alone is ⌃V (Caps Lock, a side's bit, non-coalesced aren't looked at).
    static let held = CGEventFlags([.maskShift, .maskControl, .maskAlternate, .maskCommand]).rawValue

    public init() {}

    /// A field of this input method's in use: its keys may be ours.
    public mutating func attach(wantsKeys: Bool = false) {
        generation &+= 1
        attached = true
        (self.wantsKeys, suggestionOnly) = (wantsKeys, false)
        takenKeys.removeAll()
        mainBehind = false
    }

    /// None in use: every key goes on, the keys taken and what showed forgotten.
    public mutating func detach() {
        (attached, wantsKeys, mainBehind, suggestionOnly) = (false, false, false, false)
        takenKeys.removeAll()
    }

    /// Where a key down (`keyDown`) or up of `keyCode` with `flags` (`CGEventFlags`' bits) goes.
    public mutating func route(keyDown: Bool, keyCode: Int64, flags: UInt64) -> Route {
        guard attached else { return .pass }
        guard keyDown else { return takenKeys.remove(keyCode) != nil ? .take : .pass }
        let modifiers = flags & Self.held
        let controlV = keyCode == Self.v && modifiers == CGEventFlags.maskControl.rawValue
        guard wantsKeys || controlV else { return .pass }
        guard mainBehind else { return .askMain }
        // A hung main thread can't publish a change of focus. Keep typing and system shortcuts working, while still
        // keeping ⌘V out of apps such as Terminal and Notes when a command draft or panel is active.
        let commandV = keyCode == Self.v && modifiers == CGEventFlags.maskCommand.rawValue && !suggestionOnly
        guard controlV || commandV || (modifiers == 0 && Self.panelKeys.contains(keyCode)) else { return .pass }
        took(keyCode: keyCode)
        return .take
    }

    /// The main thread took `keyCode`'s key down: its key up is taken too.
    public mutating func took(keyCode: Int64) {
        if attached { takenKeys.insert(keyCode) }
    }

    /// The main thread didn't answer a key in time: route keys without asking it until it answers again.
    public mutating func mainDidNotAnswer() { mainBehind = true }

    /// The main thread got to what it was asked: it is asked again.
    public mutating func mainAnswers() { mainBehind = false }
}
