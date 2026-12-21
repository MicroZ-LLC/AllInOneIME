import AllInOneIMECore
import CoreGraphics

public struct KeyTapState: Sendable {
    public enum Route: Sendable, Equatable {
        case pass
        case take
        case askMain
    }

    public private(set) var generation: UInt64 = 0
    public private(set) var attached = false
    public var wantsKeys = false
    public var suggestionOnly = false
    public var chord: (keyCode: Int64, flags: UInt64)?
    public private(set) var takenKeys: Set<Int64> = []
    public private(set) var mainBehind = false

    static let v: Int64 = 9
    private static let panelKeys = Set([VirtualKey.down, VirtualKey.up, VirtualKey.right, VirtualKey.escape,
                                        VirtualKey.returnKey, VirtualKey.keypadEnter, VirtualKey.tab].map(Int64.init))
    static let held = CGEventFlags([.maskShift, .maskControl, .maskAlternate, .maskCommand]).rawValue

    public init() {}

    public mutating func attach(wantsKeys: Bool = false) {
        generation &+= 1
        attached = true
        (self.wantsKeys, suggestionOnly) = (wantsKeys, false)
        takenKeys.removeAll()
        mainBehind = false
    }

    public mutating func detach() {
        (attached, wantsKeys, mainBehind, suggestionOnly) = (false, false, false, false)
        takenKeys.removeAll()
    }

    public mutating func route(keyDown: Bool, keyCode: Int64, flags: UInt64) -> Route {
        guard attached else { return .pass }
        guard keyDown else { return takenKeys.remove(keyCode) != nil ? .take : .pass }
        let modifiers = flags & Self.held
        let controlV = keyCode == Self.v && modifiers == CGEventFlags.maskControl.rawValue
        let chord = self.chord.map { keyCode == $0.keyCode && modifiers == $0.flags } ?? false
        guard wantsKeys || controlV || chord else { return .pass }
        guard mainBehind else { return .askMain }
        let commandV = keyCode == Self.v && modifiers == CGEventFlags.maskCommand.rawValue && !suggestionOnly
        guard controlV || commandV || chord || (modifiers == 0 && Self.panelKeys.contains(keyCode)) else { return .pass }
        took(keyCode: keyCode)
        return .take
    }

    public mutating func took(keyCode: Int64) {
        if attached { takenKeys.insert(keyCode) }
    }

    public mutating func mainDidNotAnswer() { mainBehind = true }

    public mutating func mainAnswers() { mainBehind = false }
}
