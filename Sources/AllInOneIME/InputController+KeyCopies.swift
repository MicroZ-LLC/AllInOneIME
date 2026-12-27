import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import os

extension AllInOneIMEInputController {
    @MainActor static var keyEchoes = KeyEchoes()
    @MainActor private static var refusedAtTap: [(key: KeyEchoes.Key, by: ObjectIdentifier)] = []

    @MainActor
    func answeredOnce(_ event: NSEvent, _ handle: () -> Bool) -> Bool {
        let key = MacKeyEvents.echoKey(event), now = ProcessInfo.processInfo.systemUptime, tap = atTap
        if let copy = Self.keyEchoes.original(of: key, now: now, atTap: tap), !refusedByAnother(copy.key) {
            Self.logKeyCopy(key, of: copy.key, late: (now - event.timestamp) * 1000)
            return copy.handled
        }
        let handled = handle()
        Self.keyEchoes.answered(key, now: now, handled: handled, atTap: tap)
        if tap, !handled { Self.refusedAtTap = Self.refusedAtTap.suffix(KeyEchoes.kept - 1) + [(key, ObjectIdentifier(self))] }
        return handled
    }

    @MainActor
    private func refusedByAnother(_ key: KeyEchoes.Key) -> Bool {
        guard let index = Self.refusedAtTap.lastIndex(where: { $0.key == key }) else { return false }
        return Self.refusedAtTap.remove(at: index).by != ObjectIdentifier(self)
    }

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
