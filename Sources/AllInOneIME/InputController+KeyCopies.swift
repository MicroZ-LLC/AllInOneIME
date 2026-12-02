import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import os

extension AllInOneIMEInputController {
    /// The key downs answered lately, whatever the text field (a copy may reach another one).
    @MainActor static var keyEchoes = KeyEchoes()

    /// `event`, a key down at the key tap (`atTap`) or handed over by the app, answered by `handle` unless it is a copy
    /// of one answered before (`KeyEchoes`: the same event again, or the tap's key back from the app), which is answered
    /// as that one was and nothing else sees.
    @MainActor
    func answeredOnce(_ event: NSEvent, _ handle: () -> Bool) -> Bool {
        let key = MacKeyEvents.echoKey(event), now = ProcessInfo.processInfo.systemUptime, tap = atTap
        if let copy = Self.keyEchoes.original(of: key, now: now, atTap: tap) {
            Self.logKeyCopy(key, of: copy.key, late: (now - event.timestamp) * 1000)
            return copy.handled
        }
        let handled = handle()
        Self.keyEchoes.answered(key, now: now, handled: handled, atTap: tap)
        return handled
    }

    /// `log stream --level debug --predicate 'subsystem == "com.allinoneime.inputmethod.AllInOneIME" AND eventMessage
    /// BEGINSWITH "a keyDown came twice"'`: how long after the event's time the copy came, and where it isn't the very
    /// same event (the key tap's key back from the app) what of it differs: its flags, how far apart the times are,
    /// whether what it types or its repeat differs. Never the key or what it types.
    private static func logKeyCopy(_ key: KeyEchoes.Key, of first: KeyEchoes.Key, late: Double) {
        guard key != first else {
            log.debug("a keyDown came twice; the copy was dropped (\(late, format: .fixed(precision: 1), privacy: .public) ms after its time)")
            return
        }
        let apart = (key.timestamp - first.timestamp) * 1000
        let characters = key.characters == first.characters ? "the same" : "other", isRepeat = key.isRepeat == first.isRepeat ? "the same" : "other"
        log.debug("""
            a keyDown came twice: the key tap's, handed over by the app; the copy was dropped (\(late, format: .fixed(precision: 1), privacy: .public) \
            ms after its time; flags \(first.modifiers, format: .hex(includePrefix: true), privacy: .public) at the tap, \
            \(key.modifiers, format: .hex(includePrefix: true), privacy: .public) handed over; times \
            \(apart, format: .fixed(precision: 3), privacy: .public) ms apart; \(characters, privacy: .public) characters, \
            \(isRepeat, privacy: .public) repeat)
            """)
    }
}
