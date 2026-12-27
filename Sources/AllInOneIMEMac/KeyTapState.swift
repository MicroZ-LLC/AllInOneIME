import AllInOneIMECore
import CoreGraphics
import Foundation

public struct KeyTapState: Sendable {
    public enum Route: Sendable, Equatable {
        case pass
        case take
        case askMain
    }

    public enum Order: Sendable, Equatable {
        case ask
        case follow
        case wait(TimeInterval)
    }

    private struct KeyOnTheWay {
        var keyCode: Int64
        var held: UInt64
        var waitedFor: TimeInterval
        var until: TimeInterval
    }

    public private(set) var generation: UInt64 = 0
    public private(set) var field: UInt64 = 0
    public private(set) var attached = false
    public var wantsKeys = false
    public var takesOption = false
    public private(set) var takenOptions: Set<Int64> = []
    public var suggestionOnly = false
    public var chord: (keyCode: Int64, flags: UInt64)?
    public private(set) var takenKeys: Set<Int64> = []
    public private(set) var mainBehind = false
    private var commandWentOn = false
    public private(set) var noTextField = false
    public private(set) var focusEpoch: UInt64 = 0
    public private(set) var handOverAwaited = false
    private var onTheWay: [KeyOnTheWay] = []
    public static let handOverLimit: TimeInterval = 0.15
    private var shiftAlone = false
    private var switchesOnTheWay: [(pressed: TimeInterval, until: TimeInterval)] = []
    private static let switchLimit: TimeInterval = 1
    private static let sameTime: TimeInterval = 0.005

    static let v: Int64 = 9
    private static let optionKeys: Set<Int64> = [58, 61]
    private static let shiftKeys: Set<Int64> = [56, 60]
    private static let capsLock: Int64 = 57
    private static let panelKeys = Set([VirtualKey.down, VirtualKey.up, VirtualKey.right, VirtualKey.escape,
                                        VirtualKey.returnKey, VirtualKey.keypadEnter, VirtualKey.tab].map(Int64.init))
    private static let waitingKeys = panelKeys.union([VirtualKey.left, VirtualKey.delete, VirtualKey.forwardDelete, VirtualKey.home,
                                                      VirtualKey.end, VirtualKey.pageUp, VirtualKey.pageDown].map(Int64.init))
    private static let focusKeys = Set([VirtualKey.tab, VirtualKey.returnKey, VirtualKey.keypadEnter, VirtualKey.escape].map(Int64.init))
    static let held = CGEventFlags([.maskShift, .maskControl, .maskAlternate, .maskCommand]).rawValue

    public init() {}

    public mutating func handOff(wantsKeys: Bool) {
        guard attached else { return attach(wantsKeys: wantsKeys) }
        field &+= 1
        (self.wantsKeys, suggestionOnly) = (wantsKeys, false)
        focusMayMove()
    }

    public mutating func attach(wantsKeys: Bool = false) {
        generation &+= 1
        field &+= 1
        attached = true
        (self.wantsKeys, suggestionOnly) = (wantsKeys, false)
        (takesOption, takenOptions) = (false, [])
        takenKeys.removeAll()
        onTheWay.removeAll()
        mainBehind = false
        focusMayMove()
    }

    public mutating func detach() {
        (attached, wantsKeys, mainBehind, suggestionOnly) = (false, false, false, false)
        (takesOption, takenOptions) = (false, [])
        takenKeys.removeAll()
        onTheWay.removeAll()
        focusMayMove()
    }

    @discardableResult
    public mutating func focusMayMove() -> UInt64 {
        noTextField = false
        focusEpoch &+= 1
        return focusEpoch
    }

    public mutating func focusTold(noTextField: Bool, epoch: UInt64) {
        guard attached, epoch == focusEpoch else { return }
        self.noTextField = noTextField
    }

    public func mayMoveFocus(keyCode: Int64, flags: UInt64) -> Bool {
        guard attached, let chord else { return false }
        let modifiers = flags & Self.held
        if keyCode == chord.keyCode && modifiers == chord.flags { return false }
        let commandOrControl = CGEventFlags([.maskCommand, .maskControl]).rawValue
        return noTextField || Self.focusKeys.contains(keyCode) || modifiers & commandOrControl != 0
    }

    public mutating func route(keyDown: Bool, keyCode: Int64, flags: UInt64) -> Route {
        if keyDown { shiftAlone = false }
        guard attached else { return .pass }
        guard keyDown else {
            if takenKeys.remove(keyCode) != nil { return .take }
            passed(flags: flags)
            return .pass
        }
        let modifiers = flags & Self.held
        let controlV = keyCode == Self.v && modifiers == CGEventFlags.maskControl.rawValue
        let chord = (wantsKeys || !noTextField) && isChord(keyCode, flags)
        guard wantsKeys || controlV || chord else {
            keyWentOn(flags: flags)
            return .pass
        }
        guard mainBehind else { return .askMain }
        let commandV = keyCode == Self.v && modifiers == CGEventFlags.maskCommand.rawValue && !suggestionOnly
        guard controlV || commandV || chord || (modifiers == 0 && Self.panelKeys.contains(keyCode)) else {
            keyWentOn(flags: flags)
            return .pass
        }
        took(keyCode: keyCode)
        return .take
    }

    public mutating func routeModifier(keyCode: Int64, flags: UInt64) -> Route {
        guard attached else { return .pass }
        if Self.optionKeys.contains(keyCode) {
            if takenOptions.remove(keyCode) != nil { return .askMain }
            if takesOption, !mainBehind, flags & Self.held == CGEventFlags.maskAlternate.rawValue { return .askMain }
        }
        passed(flags: flags)
        return .pass
    }

    public mutating func modifierWentOn(keyCode: Int64, flags: UInt64, pressedAt pressed: TimeInterval, at now: TimeInterval) {
        let held = flags & Self.held
        let tapped = Self.shiftKeys.contains(keyCode) && held == 0 && shiftAlone
        shiftAlone = Self.shiftKeys.contains(keyCode) && held == CGEventFlags.maskShift.rawValue
        guard attached, !noTextField, tapped || keyCode == Self.capsLock else { return }
        switchesOnTheWay.removeAll { $0.until <= now }
        switchesOnTheWay.append((pressed, now + Self.switchLimit))
    }

    private mutating func switchHandedOver(keyCode: Int64, flags: UInt64, pressedAt pressed: TimeInterval) {
        let released = Self.shiftKeys.contains(keyCode) && flags & CGEventFlags.maskShift.rawValue == 0
        guard released || keyCode == Self.capsLock else { return }
        switchesOnTheWay.removeAll { pressed <= 0 || $0.pressed <= pressed + Self.sameTime }
    }

    private mutating func keyWentOn(flags: UInt64) {
        if mainBehind, flags & CGEventFlags.maskCommand.rawValue != 0 { commandWentOn = true }
        passed(flags: flags)
    }

    public mutating func passed(flags: UInt64) {
        if flags & CGEventFlags.maskAlternate.rawValue != 0 { takenOptions.removeAll() }
    }

    public mutating func tookOption(keyCode: Int64) {
        if attached { takenOptions.insert(keyCode) }
    }

    public mutating func took(keyCode: Int64) {
        if attached { takenKeys.insert(keyCode) }
    }

    private static func isShortcut(_ flags: UInt64) -> Bool { flags & CGEventFlags([.maskCommand, .maskControl]).rawValue != 0 }

    public mutating func wentOn(keyCode: Int64, flags: UInt64, at now: TimeInterval) {
        guard attached, !Self.isShortcut(flags) else { return }
        onTheWay.removeAll { $0.until <= now }
        goesOn(keyCode: keyCode, flags: flags, at: now)
    }

    private mutating func goesOn(keyCode: Int64, flags: UInt64, at now: TimeInterval) {
        let waitedFor = now + Self.handOverLimit
        let until = (onTheWay.map(\.until) + switchesOnTheWay.map(\.until)).reduce(waitedFor, max)
        onTheWay.append(KeyOnTheWay(keyCode: keyCode, held: flags & Self.held, waitedFor: waitedFor, until: until))
    }

    public mutating func answered(_ answer: Bool?, keyCode: Int64, flags: UInt64, at now: TimeInterval) -> Bool {
        guard answer == false else {
            took(keyCode: keyCode)
            return true
        }
        passed(flags: flags)
        wentOn(keyCode: keyCode, flags: flags, at: now)
        return false
    }

    public mutating func answered(late standing: MainTurn.Standing, keyCode: Int64, flags: UInt64, at now: TimeInterval) -> Bool {
        let answer: Bool? = switch standing {
        case .ended(let taken): taken
        case .running: nil
        case .neverBegun: Self.typesText(keyCode: keyCode, flags: flags) && !isChord(keyCode, flags) ? false : nil
        }
        return answered(answer, keyCode: keyCode, flags: flags, at: now)
    }

    private func isChord(_ keyCode: Int64, _ flags: UInt64) -> Bool {
        chord.map { keyCode == $0.keyCode && flags & Self.held == $0.flags } ?? false
    }

    public func mayTypeLate(_ asked: UInt64) -> Bool { attached && generation == asked && !commandWentOn }

    public static func typesText(_ event: CGEvent) -> Bool {
        typesText(keyCode: event.getIntegerValueField(.keyboardEventKeycode), flags: event.flags.rawValue)
    }

    static func typesText(keyCode: Int64, flags: UInt64) -> Bool {
        flags & CGEventFlags([.maskCommand, .maskControl, .maskAlternate, .maskSecondaryFn]).rawValue == 0 && !waitingKeys.contains(keyCode)
    }

    public mutating func handedOver(keyCode: Int64, flags: UInt64 = 0, pressedAt pressed: TimeInterval = 0) {
        switchHandedOver(keyCode: keyCode, flags: flags, pressedAt: pressed)
        guard !Self.isShortcut(flags), let index = onTheWay.firstIndex(where: { $0.keyCode == keyCode }) else { return }
        onTheWay.removeSubrange(...index)
    }

    public mutating func order(keyCode: Int64, flags: UInt64, since came: TimeInterval, at now: TimeInterval) -> Order {
        onTheWay.removeAll { $0.until <= came }
        switchesOnTheWay.removeAll { $0.until <= came }
        handOverAwaited = false
        if !switchesOnTheWay.isEmpty, Self.typesText(keyCode: keyCode, flags: flags) {
            wentOn(keyCode: keyCode, flags: flags, at: now)
            return .follow
        }
        guard let last = onTheWay.last else { return .ask }
        let shortcut = flags & CGEventFlags([.maskCommand, .maskControl, .maskAlternate]).rawValue != 0
        let repeats = last.keyCode == keyCode && last.held == flags & Self.held
        if last.waitedFor > now, !repeats, shortcut || Self.waitingKeys.contains(keyCode) {
            handOverAwaited = true
            return .wait(last.waitedFor - now)
        }
        guard !shortcut else { return .ask }
        passed(flags: flags)
        goesOn(keyCode: keyCode, flags: flags, at: now)
        return .follow
    }

    public static func pressed(eventTime: UInt64, now: TimeInterval) -> TimeInterval {
        eventTime == 0 ? now : min(max(TimeInterval(eventTime) / 1_000_000_000, now - longestDelay), now)
    }

    private static let longestDelay: TimeInterval = 1

    public mutating func mainDidNotAnswer() { (mainBehind, commandWentOn) = (true, false) }

    public mutating func mainAnswers() { mainBehind = false }
}
