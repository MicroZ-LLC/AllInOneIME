import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import InputMethodKit

extension AllInOneIMEInputController {
    /// The field is left, or the app ends the composition (`.commit`, `.blur`, `.pointerDown`): a row marked during the
    /// key goes in, a result being typed out stops (its rest in with `insertingRest`), and what is composed and not yet
    /// confirmed goes, nothing of it in (#116). A stop that settles later (`settleStop`) does so in the field typed into,
    /// its rest not typed once the field is left (`.blur`); one with keys typed meanwhile (`keysWhileStopping`) settles at
    /// once, so they go in before the field is left.
    @MainActor
    func leaveField(_ event: SessionEvent, client target: IMKTextInput?, insertingRest: Bool) {
        commitRow()
        // A result waiting for WeChat's field to select the text again: given up, nothing of it in (`replaceRange`).
        cancelPendingReplace("the field left, or the app asked for what is composed")
        // A stop still settling when the field is left drops its rest, whatever the stop asked (a click outside asks for
        // the rest in), and goes on settling by itself (`settleStop`, which takes its typo out a moment later): nothing
        // is put into the field at the moment it is left.
        if case .blur = event, stopsInsertingRest != nil, keysWhileStopping.isEmpty {
            stopsInsertingRest = false
        } else {
            stopTyping(insertingRest: insertingRest, waiting: keysWhileStopping.isEmpty)
        }
        apply(session.handle(event).outputs, client: target)
    }

    /// The app cancelled the composition: nothing of it goes in, the draft and the panel go, and a result being typed out
    /// stops, its rest not typed, also where a stop already settling asked for the rest (keys typed while a stop settles
    /// go in before it, after the rest: `leaveField`).
    override func cancelComposition() {
        IMKRecorder.shared.event("cancelComposition")
        MainActor.assumeIsolated {
            commitRow()
            // A stop still settling drops its rest, whatever it asked (a click outside asks for the rest in).
            if stopsInsertingRest != nil, keysWhileStopping.isEmpty { stopsInsertingRest = false }
            stopTyping(insertingRest: false, waiting: keysWhileStopping.isEmpty)
            apply(session.handle(.cancel).outputs, client: client())
        }
        super.cancelComposition()
    }

    /// Mouse downs in other apps' windows, told to the field being typed in (`pointerOwner`, the key tap's) as
    /// `SessionEvent.pointerDown` (contract v1.4): nothing is marked in the field (`InputSession+Preedit.swift`), so no app
    /// tells the input method of a click, and a click (in this field, another one, another app) leaves what is being
    /// typed. A global monitor: it needs no Accessibility, and it never sees clicks on this process's own windows (a
    /// candidate row picks what it shows). Made once, with the key tap (`attachKeyGuard`: a field's activation, or its
    /// first key after the input method started again); not while the key tap is off (the self-test: the user's real
    /// clicks meanwhile are never its fake fields').
    @MainActor
    func watchPointerDowns() {
        watchAway()  // the screen locked, the Mac asleep: they leave a recording too (with the key tap off as well)
        guard !KeyGuard.shared.disabled else { return }
        Self.pointerOwner = self
        guard Self.pointerMonitor == nil else { return }
        Self.pointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { _ in
            MainActor.assumeIsolated { Self.pointerOwner?.pointerDown() }
        }
    }

    /// The monitor `watchPointerDowns` made, and the controller it tells now.
    @MainActor private static var pointerMonitor: Any?
    @MainActor static weak var pointerOwner: AllInOneIMEInputController?

    /// A mouse down outside our windows while this field is the one typed in (`watchPointerDowns`).
    @MainActor
    func pointerDown() {
        if composer.isComposing { log.notice("a mouse down while composing: what is being typed is dropped") }
        leaveField(.pointerDown, client: nil, insertingRest: true)
    }

    /// Accessibility told another field of the app has the focus while a draft is live, with no click and nothing told
    /// by the app (`DraftKeeper.watchField`): what is being typed is left as a click leaves it (`pointerDown`), nothing
    /// of it in and the panel hidden, and the rest of a result still being typed out isn't typed into that field.
    @MainActor
    func fieldChanged() {
        log.notice("another field has the focus while composing: what is being typed is dropped")
        // Not `leaveField(.pointerDown)`: that commits a note or a draft being typed, and the client is this field's now.
        cancelPendingReplace("another field has the focus")
        if stopsInsertingRest != nil, keysWhileStopping.isEmpty { stopsInsertingRest = false }
        stopTyping(insertingRest: false, waiting: keysWhileStopping.isEmpty)
        apply(session.handle(.cancel).outputs, client: nil)
        // Nothing of the draft is left to commit now; the click's end of a Code-mode suggestions list (`suggestionsClicked`,
        // which `.cancel` doesn't run) is all this adds, so Return in the new field never takes the old field's word.
        apply(session.handle(.pointerDown).outputs, client: nil)
        // A field of its own at the key tap too (IMK tells no activation: the app's fields share this controller), so a
        // key asked about in the old one is never answered, or its release taken, in this one (`KeyGuard`).
        attachKeyGuard()
    }
}
