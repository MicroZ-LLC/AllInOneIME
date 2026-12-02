import Foundation

/// Tells a key down handed over a second time from a new one, and what the first was answered. The owner typed "#1" in
/// 0.6.7, then "7": the field had "#17" and the session's token "#" and three characters, a key the field got once
/// reaching the input method twice. Chromium and Electron hand every modifier change over twice (`ModifierEchoes`); a key
/// down handed over again would be that, or anything else that delivers one event twice. The shell asks first, before
/// anything else sees the key (macOS: `AllInOneIMEInputController.handleKeyDown`), the same for every text field: a copy
/// may reach another one.
///
/// A copy is one of two:
///
/// - The same event again: the same key, characters, modifiers and repeat, at the very same time, no more than `window`
///   after the first came. That is never a new key: a held key's repeats come at later times (and say they are
///   repeats), and two presses are never at one time (the clock ticks every few tens of nanoseconds). However many keys
///   came between, within `window` a copy is one (a busy page hands it over after the keys typed meanwhile). A key at no
///   time (0) or at one still to come (a tool's, in another unit or from another clock) is never taken for one, nor kept.
/// - The key tap's key back from the app (0.7.7). A key the tap answered (`atTap`: the Mac's `keyAtTap`, while rows
///   show) and left to the app goes on to the app, which hands it over again: as an event of its own, which may differ
///   from the tap's in its flags' other bits (the Mac's tap event, `NSEvent(cgEvent:)`, has lost the 0x100 a keyboard's
///   key down carries, the app's has it: the owner's "CR-" in Slack, 2026-12-02, counted "CR--"), in what it types, or
///   in its time (an app may tell its own). So such a key is awaited, once: the first key down handed over (not at the
///   tap) with the same key and the same ⇧ ⌃ ⌥ ⌘ (`held`) within `window` of it is its copy, whatever else it says, and
///   the oldest awaited goes first. Two quick presses of one key ("--", "ll") are each at the tap first, each awaited
///   once, so each press is one and each copy one; a key the tap took (true) no app has, and one the tap didn't ask
///   about (no rows showing) is awaited by nothing: a key handed over then is new. A key at the tap is never a copy.
///   The copy is kept too, for its own copies (a page hands a key over twice). A key the app never hands over (a ⌘
///   shortcut its menu takes) stays awaited until `window` has passed: the same key handed over meanwhile, one the tap
///   didn't ask about, is taken for its copy and answered as the tap answered it (the app's).
///
/// The copy is answered as the first was (taken or the app's) and nothing else sees it.
public struct KeyEchoes: Equatable, Sendable {
    /// How many key downs it keeps: far more than come within `window` (a fast typist's ten a second, a held key's
    /// repeats thirty); past that, the one that came first is forgotten.
    public static let kept = 64

    /// How long after the first a copy may come, in seconds: Chromium's copies of a modifier change come within tens of
    /// milliseconds, a busy page's after hundreds, about a second at most (`ModifierEchoes`). A key down that comes again
    /// later is one of its own.
    public static let window: TimeInterval = 2

    /// ⇧ ⌃ ⌥ ⌘ in `Key.modifiers` (the same bits in the Mac's `NSEvent.ModifierFlags` and `CGEventFlags`, as
    /// `PostedKeys.Key.held`): what the app's event of the tap's key has as the tap's, whatever its other bits (Caps Lock,
    /// a side, 0x100).
    public static let held: UInt = 0x1E_0000

    /// A key down as the shell has it: `keyCode` the key, `characters` what it types, `modifiers` the event's modifier
    /// flags with every bit it has (the Mac's `NSEvent.modifierFlags.rawValue`), `isRepeat` sent again because the key is
    /// held, `timestamp` its time (the Mac's `NSEvent.timestamp`).
    public struct Key: Equatable, Sendable {
        public var keyCode: UInt16
        public var characters: String
        public var modifiers: UInt
        public var isRepeat: Bool
        public var timestamp: TimeInterval

        public init(keyCode: UInt16, characters: String, modifiers: UInt, isRepeat: Bool = false, timestamp: TimeInterval) {
            self.keyCode = keyCode
            self.characters = characters
            self.modifiers = modifiers
            self.isRepeat = isRepeat
            self.timestamp = timestamp
        }

        /// The same key with the same ⇧ ⌃ ⌥ ⌘, whatever else it says.
        func isLike(_ other: Key) -> Bool {
            keyCode == other.keyCode && modifiers & KeyEchoes.held == other.modifiers & KeyEchoes.held
        }
    }

    private struct Answered: Equatable, Sendable {
        var key: Key
        /// When it came, on the clock `now` is on.
        var came: TimeInterval
        var handled: Bool
        /// Answered at the key tap and left to the app, which hasn't handed it over yet.
        var awaited = false
    }

    /// The key downs answered within `window`, the one that came first first.
    private var answered: [Answered] = []

    public init() {}

    /// `key` came, at `now` on the clock its time is on (the Mac's `ProcessInfo.systemUptime`), at the key tap (`atTap`)
    /// or handed over by the app: what the first was answered when it is a copy (true: the input method took it), to
    /// answer the same and do nothing else; nil when it is new, to be handled, then told (`answered`).
    public mutating func copy(of key: Key, now: TimeInterval, atTap: Bool = false) -> Bool? {
        original(of: key, now: now, atTap: atTap)?.handled
    }

    /// As `copy`, with the first's key: what the copy is of (the tap's key, for one the app handed over again).
    public mutating func original(of key: Key, now: TimeInterval, atTap: Bool = false) -> (key: Key, handled: Bool)? {
        forget(now)
        guard !atTap else { return nil }
        if Self.keepable(key, now: now), let index = answered.lastIndex(where: { $0.key == key }) {
            answered[index].awaited = false
            return (answered[index].key, answered[index].handled)
        }
        guard let index = answered.firstIndex(where: { $0.awaited && $0.key.isLike(key) }) else { return nil }
        answered[index].awaited = false
        let first = answered[index]
        if Self.keepable(key, now: now) {
            answered.append(Answered(key: key, came: now, handled: first.handled), keepingLast: Self.kept)
        }
        return (first.key, first.handled)
    }

    /// A new key down came at `now` and was answered `handled`: kept for its copies. At the key tap (`atTap`) and left to
    /// the app, it is awaited from the app once, whatever its time.
    public mutating func answered(_ key: Key, now: TimeInterval, handled: Bool, atTap: Bool = false) {
        forget(now)
        let awaited = atTap && !handled
        guard awaited || Self.keepable(key, now: now) else { return }
        answered.append(Answered(key: key, came: now, handled: handled, awaited: awaited), keepingLast: Self.kept)
    }

    /// The key downs that came more than `window` ago, or at a time still to come (another clock), forgotten.
    private mutating func forget(_ now: TimeInterval) {
        answered.removeAll { $0.came > now || now - $0.came > Self.window }
    }

    /// A key at a time of its own, not yet to come.
    private static func keepable(_ key: Key, now: TimeInterval) -> Bool { key.timestamp > 0 && key.timestamp <= now }
}
