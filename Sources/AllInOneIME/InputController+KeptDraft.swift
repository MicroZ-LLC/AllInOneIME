import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Carbon
import InputMethodKit

// A draft kept for the field that lost the focus without a click (#180, the core's InputSession+KeptDraft.swift), as
// the Mac tells whether the field taking the focus is that one. A different controller's never is, but it isn't always
// a field: the app switched to (Calculator, Finder) activates its controller with no text field focused, so the draft
// stays kept until Accessibility tells another text field of its app has the focus (another app's, as an editor
// `⌘Tab` went to, says nothing of it), or a key is typed in the app switched to (#200). The same controller's
// (a page's fields share one, and so do a window's text fields) only where Accessibility tells the same element, a
// text field or area, has the focus as when the draft was started, with the caret where it was left; where that can't
// be told (Accessibility not allowed, the element not a text field: a page whose app doesn't tell its fields), the
// draft goes, as before #180, rather than show in another field. The exceptions, with Accessibility allowed: an app
// that tells no field at all (`FieldInfo.tellsNoField`: WeChat), where no element told is its field, each time (the
// review of 0.7.6, fix 1); and an app built on Chromium or Electron (`chromiumApp`) that told no element at all either
// time (Obsidian's tree asleep), never one that told an element that is no text field (a page's web area) or whose
// subrole wasn't read. In such an app the element is asked of the app itself, its tree woken first
// (`FocusedField.identity(in:chromium:)`: Obsidian's never shows up as the system-wide one). Never in a password field
// or while secure input is on. It goes too when another input source is selected, the screen locks or sleeps, and
// after ten minutes (the owner, 2026-11-26, after the review of PR #188). While a draft is live, the field it was
// started in is watched the same way (`DraftKeeper.watchField`): another field of the app taking the focus with no
// click and nothing told (a page's fields share one client) ends it as a click does.

extension AllInOneIMEInputController {
    /// `deactivateServer`: the field lost the focus without a click (a click came first, as `pointerDown`). What was
    /// being typed is kept for it by the session (nothing of it in, the panel hidden) and comes back with the focus
    /// (`takeFocus`), unless the field can't be told again: then it goes. Another controller activated first (its
    /// activation told before this field's end) is asked about as one activated after is (`DraftKeeper.watchFocus`).
    /// Another input source selected (ABC) is leaving what is typed, not the field losing the focus (the owner,
    /// 2026-11-15): nothing of it stays, whether or not the system had it committed first. Told a second time for the
    /// same draft (the client gone by then), it changes nothing of what was kept the first time.
    @MainActor
    func leaveFocus(client: IMKTextInput?) {
        let keeper = DraftKeeper.shared
        let keptBefore = session.keepsDraft && keeper.owner === self
        leaveField(.blur, client: client, insertingRest: false)
        keeper.left(by: self)  // what was asked for the focus it had is no longer waited for
        guard session.keepsDraft, !keptBefore else { return }
        if !keeper.readers.sourceIsOurs() { return dropKeptDraft("another input source") }
        guard let element = keeper.elementTypedIn(by: self) else { return dropKeptDraft("the field can't be told again") }
        keeper.keep(for: self, element: element, caret: client?.selectedRange())
        log.notice("the focus lost while composing: what is being typed is kept for the field")
        if let other = Self.activeController, other !== self { keeper.watchFocus(of: other, app: other.fieldApp) }
    }

    /// `activateServer`: the session is told the field took the focus. A draft kept for a field (`leaveFocus`) comes
    /// back in that field only. Another controller activated leaves it kept, hidden, unless Accessibility tells a text
    /// field of the draft's app other than its own has the focus (`DraftKeeper.watchFocus`; another app's field says
    /// nothing of it), or a key is typed there (`withKeptDraftHeld`): an app switched to may have none (#200). This
    /// one's holds it (`InputSession.holdKeptDraft`) until Accessibility told which element has the focus
    /// (`DraftKeeper.verify`, off the main thread), and never with the caret elsewhere or while secure input is on.
    @MainActor
    func takeFocus(_ field: FieldInfo, client: IMKTextInput?) {
        let keeper = DraftKeeper.shared
        if let owner = keeper.owner, owner !== self { keeper.watchFocus(of: self, app: fieldApp(field.app)) }
        if session.keepsDraft {
            if keeper.owner !== self {
                dropKeptDraft("the field can't be told again")
            } else if services.secureInputActive() {
                dropKeptDraft("secure input is on")
            } else if let left = keeper.caret, let now = client?.selectedRange(), left.location != NSNotFound,
                      now.location != NSNotFound, !NSEqualRanges(left, now) {
                dropKeptDraft("the caret is elsewhere: another field of the app")
            } else {
                session.holdKeptDraft()
                keeper.verify(self, client: client, field: field, app: fieldApp(field.app))
            }
        }
        apply(session.handle(.focus(field)).outputs, client: client)
    }

    /// The draft kept for this controller's field goes, nothing of it in (`SessionEvent.cancel`), and nothing of it is
    /// remembered.
    @MainActor
    func dropKeptDraft(_ why: StaticString) {
        if DraftKeeper.shared.owner === self { DraftKeeper.shared.forget() }
        guard session.keepsDraft else { return }
        log.notice("the kept draft is dropped (\(why, privacy: .public))")
        apply(session.handle(.cancel).outputs, client: nil)
    }

    /// The field Accessibility told to be the one left: the panel and the draft as they were (`InputSession.releaseKeptDraft`).
    @MainActor
    func showKeptDraft(client: IMKTextInput?) {
        log.notice("back in the field: the kept draft shows again")
        apply(session.releaseKeptDraft(), client: client)
    }

    /// A key or a modifier key handed to the session (`handle`). On the Mac a kept draft shows only once Accessibility
    /// told the field (`DraftKeeper.verify`), so one still kept is held for the key (`InputSession.holdKeptDraft`): the
    /// session drops it before the key acts (a modifier let go that does nothing leaves it), and nothing of it stays
    /// remembered. A key (`typing`, a key down: what starts a draft too) typed in another controller's field drops the
    /// draft kept first: that field has the focus, where Accessibility couldn't tell it (#200); a modifier changed there
    /// (⌘ let go after ⌘-Tab) types nothing.
    @MainActor
    func withKeptDraftHeld(typing: Bool = false, _ handle: () -> SessionResponse) -> SessionResponse {
        if typing, let owner = DraftKeeper.shared.owner, owner !== self { owner.dropKeptDraft("another field is typed in") }
        guard session.keepsDraft else { return handle() }
        session.holdKeptDraft()
        let response = handle()
        if !session.keepsDraft {
            log.notice("the kept draft is dropped (a key before the field was told)")
            if DraftKeeper.shared.owner === self { DraftKeeper.shared.forget() }
        }
        return response
    }

    /// A key started a draft (`handleNewKeyDown`): which element has the focus is asked now, while the field is typed
    /// in, for telling it again should it lose the focus (`DraftKeeper.typedIn`). Never for the self-test's fields (it
    /// would read the user's own frontmost app).
    @MainActor
    func draftStarted() {
        guard clientOverride == nil else { return }
        DraftKeeper.shared.typedIn(by: self)
    }

    /// The app of this controller's field (`activeApp`), as `DraftKeeper` asks its element.
    @MainActor
    var fieldApp: FieldApp { fieldApp(activeApp) }

    /// `app` (a bundle id) and whether it is built on Chromium or Electron with a tree to wake (`wakesTree`).
    @MainActor
    func fieldApp(_ app: String?) -> FieldApp { FieldApp(id: app, chromium: wakesTree(app)) }

    /// Whether `app` (a bundle id) is built on Chromium or Electron (`chromiumApp`) with an accessibility tree to wake
    /// for its focused element (`FocusedField.element(in:chromium:)`): never an app that tells no field
    /// (`FieldInfo.tellsNoField`: WeChat, among `ChromiumApps`' apps, tells none woken or not), where a wait for one
    /// would only hold up every read (an "@" parks the keys after it until its selection is read).
    @MainActor
    func wakesTree(_ app: String?) -> Bool { chromiumApp(app) && !FieldInfo(app: app).tellsNoField }

    @MainActor
    func hidePanelIfOwned() {
        let panel = CandidatePanel.shared
        if panel.owner == nil || panel.owner === self {
            panel.hide()
        }
    }
}

/// Which element has the focus, as Accessibility tells it (`FocusedField.identity`): one field told from another of the
/// same app. `secure`: a password field. `process`: the app it is of (nil: not told, a test's).
struct FieldIdentity: Equatable, @unchecked Sendable {
    /// An `AXUIElement` (a test's: any CF value), compared as Core Foundation compares them.
    let element: CFTypeRef
    var secure = false
    var process: pid_t?

    static func == (a: FieldIdentity, b: FieldIdentity) -> Bool { CFEqual(a.element, b.element) }
}

/// What Accessibility told of the element with the focus (`FocusedField.identity`): the field it is (nil: none, no text
/// field or area, or its subrole not read), and whether any element was told at all (`told`): an app whose tree tells
/// none (Obsidian's asleep) from one that tells an element that is no field (a page's web area).
struct FieldRead: Sendable {
    var field: FieldIdentity?
    var told: Bool
}

/// The app a field is of (its bundle id; nil: not told) and whether it is built on Chromium or Electron with a tree to
/// wake (`AllInOneIMEInputController.wakesTree`): what its element is asked of (`DraftKeeperReaders.fieldIdentity`).
struct FieldApp: Sendable {
    var id: String?
    var chromium = false
}

/// What keeping a draft asks of this Mac, or of a test: the element with the focus in a field's app (off the main thread:
/// it may wait on an app), whether the input source selected is this input method's, whether Accessibility is allowed
/// (without it no element is told, in any app), the process of the app in front, and where the system tells every
/// process of the screen locked and of another input source selected.
struct DraftKeeperReaders {
    var fieldIdentity: @Sendable (FieldApp) -> FieldRead = { FocusedField.identity(in: $0.id, chromium: $0.chromium) }
    /// A test's element with the focus, the same whatever the app (`fieldIdentity`): nil, no element told at all.
    var identity: @Sendable () -> FieldIdentity? {
        get { { [fieldIdentity] in fieldIdentity(FieldApp()).field } }
        set {
            fieldIdentity = { _ in
                let field = newValue()
                return FieldRead(field: field, told: field != nil)
            }
        }
    }
    var sourceIsOurs: @MainActor () -> Bool = { InputSourceRegistrar.currentSourceID() == InputSourceRegistrar.sourceID }
    var trusted: @MainActor () -> Bool = { AXIsProcessTrusted() }
    var frontmostProcess: @Sendable () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    var distributed: NotificationCenter = DistributedNotificationCenter.default()
}

/// What Accessibility told of the field a draft was started in: no field at all (`identity` nil) is an answer too, and
/// so is no element at all (`noElement`: Obsidian's tree asleep).
struct TypedIn {
    let identity: FieldIdentity?
    var noElement = false
}

/// The one draft kept for a field that lost the focus (`AllInOneIMEInputController.leaveFocus`): whose it is, the
/// element and the caret it was left in, and what ends it without the field (`watch`, `watchFocus`, `life`).
@MainActor
final class DraftKeeper {
    static let shared = DraftKeeper()

    var readers = DraftKeeperReaders()
    /// How long a draft is kept, as the session has it (`InputSession.keptDraftLife`); how long after the focus the
    /// element is asked (the app in front and its focused element settle after the input method is told).
    var life = InputSession.keptDraftLife
    var settle: TimeInterval = 0.1
    /// How often the element with the focus is asked again while a draft is live (`watchField`).
    var poll: TimeInterval = 0.12

    /// The controller whose session keeps a draft, the element its field is (`noElement`: none told at all) and the
    /// caret as it was left.
    private(set) weak var owner: AllInOneIMEInputController?
    private(set) var element: FieldIdentity?
    private(set) var noElement = false
    private(set) var caret: NSRange?
    /// Counts the drafts kept and forgotten: an answer asked for one (`watchFocus`) is dropped once it went.
    private var keeping = 0
    /// Counts what ends a wait for the element with the focus (`verify`): an answer for an earlier one is dropped.
    /// `waited`: the count of the wait an answer is still owed to, nil once it came, the field was left or the draft went.
    var verifying = 0
    private var waited: Int?
    /// The element told while a draft was started: by which controller, in which of its activations.
    private var typing: Typing?
    private struct Typing {
        let by: WeakBox<AllInOneIMEInputController>
        let session: Int
        var told: Bool
        var element: FieldIdentity?
        /// No element told at all (`FieldRead.told`), not even one that is no field.
        var noElement = false
        /// The app it is asked of (`DraftKeeperReaders.fieldIdentity`).
        let app: FieldApp
    }
    private var expiry: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []
    /// Counts the live drafts whose field is watched (`watchField`): the poll of an earlier one stops.
    private var watching = 0

    /// A draft started in `controller`'s field: the element with the focus is asked, off the main thread, and kept if
    /// the field is still the one typed in when it is told; from then on it is watched while the draft is live.
    func typedIn(by controller: AllInOneIMEInputController) {
        let (box, session, read, app) = (WeakBox(controller), controller.fieldSession, readers.fieldIdentity, controller.fieldApp)
        typing = Typing(by: box, session: session, told: false, element: nil, app: app)
        watching += 1
        DispatchQueue.global(qos: .userInitiated).async {
            let read = read(app)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let controller = box.value, controller.fieldSession == session,
                          let typing = self.typing, typing.by === box else { return }
                    self.typing?.told = true
                    self.typing?.element = read.field
                    self.typing?.noElement = !read.told
                    self.watchField(of: controller)
                }
            }
        }
    }

    /// While `controller`'s draft is live in the text field it was started in (`typing`), the element with the focus is
    /// asked again every `poll`, off the main thread: another element of the same app told (focus moved by the page's
    /// script, an AX press: no click, and an app with one IMK client for all its fields, as Chrome's pages, tells the
    /// input method nothing) ends the draft as a click does (`fieldChanged`), before a key can put it into that field.
    /// No element told, then or now, changes nothing (WeChat tells no field; Accessibility not allowed; a page whose
    /// focus is no text field), nor does another app's (an app switched to is told by `deactivateServer`, which keeps the
    /// draft for its field): while another app is in front, Accessibility isn't asked at all (`askAgain`). It stops
    /// once the draft ended, is kept, or another started; never for the self-test's fields (`draftStarted`).
    private func watchField(of controller: AllInOneIMEInputController) {
        guard let typing, let element = typing.element, typing.by.value === controller else { return }
        watching += 1
        // The app in front now is the draft's (not the process its element tells: a page's may be a helper's, a launcher's
        // panel is none in front).
        askAgain(Watch(token: watching, by: WeakBox(controller), session: controller.fieldSession, element: element,
                       front: readers.frontmostProcess(), app: typing.app))
    }

    /// The live draft `watchField` watches: which poll, whose, in which activation, the element it was started in.
    private struct Watch: Sendable {
        let token: Int
        let by: WeakBox<AllInOneIMEInputController>
        let session: Int
        let element: FieldIdentity
        /// The app in front when it started (nil: not told): another one in front later is not the draft's.
        let front: pid_t?
        /// The draft's app, its element asked of (`DraftKeeperReaders.fieldIdentity`).
        let app: FieldApp
    }

    /// The controller whose draft `watch` is about while it is still live there (not kept, no other one watched).
    private func live(_ watch: Watch) -> AllInOneIMEInputController? {
        guard watch.token == watching, let controller = watch.by.value, controller.fieldSession == watch.session,
              controller.composer.isComposing, !controller.session.keepsDraft else { return nil }
        return controller
    }

    /// One poll of `watchField`'s: a moment later, the element with the focus asked off the main thread (one read at a
    /// time: a slow app's answer is waited for before the next is asked), compared on it. While another app is in front
    /// (not the one in front when the draft started), nothing is asked: what Accessibility would tell is that app's, and it is asked again a
    /// poll later.
    private func askAgain(_ watch: Watch) {
        DispatchQueue.main.asyncAfter(deadline: .now() + poll) {
            MainActor.assumeIsolated {
                guard self.live(watch) != nil else { return }
                if let own = watch.front, self.readers.frontmostProcess() != own { return self.askAgain(watch) }
                let read = self.readers.fieldIdentity
                DispatchQueue.global(qos: .userInitiated).async {
                    let now = read(watch.app).field
                    DispatchQueue.main.async {
                        MainActor.assumeIsolated {
                            guard let controller = self.live(watch) else { return }
                            guard let now, now != watch.element, now.process == watch.element.process else {
                                return self.askAgain(watch)
                            }
                            controller.fieldChanged()
                        }
                    }
                }
            }
        }
    }

    /// The element `controller`'s field was told to be while what it composes was started, in this activation of it.
    /// Its `identity` is nil where Accessibility told no field (WeChat's whole window, Accessibility not allowed, a page
    /// whose focus is no text element): the draft is kept, and comes back only in an app that tells no field, or one
    /// built on Chromium or Electron that told no element at all (`TypedIn.noElement`), with Accessibility allowed
    /// (`verify`); another app's field typed in drops it (`watchFocus` can't tell one from it).
    /// The result is nil where the answer is not in yet, or a password field was told.
    func elementTypedIn(by controller: AllInOneIMEInputController) -> TypedIn? {
        guard let typing, typing.by.value === controller, typing.session == controller.fieldSession, typing.told,
              typing.element?.secure != true else { return nil }
        return TypedIn(identity: typing.element, noElement: typing.noElement)
    }

    /// `controller`'s session keeps a draft for the field `element` is, left with `caret`: until it is back there, or
    /// `life` went by. A draft another controller still kept goes.
    func keep(for controller: AllInOneIMEInputController, element: TypedIn, caret: NSRange?) {
        if let owner, owner !== controller { owner.dropKeptDraft("another field keeps a draft") }
        (owner, self.element, noElement, self.caret) = (controller, element.identity, element.noElement, caret)
        keeping += 1
        watch()
        expiry?.cancel()
        let expiry = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.drop("kept longer than ten minutes") } }
        self.expiry = expiry
        DispatchQueue.main.asyncAfter(deadline: .now() + life, execute: expiry)
    }

    /// Nothing is kept any more (the draft came back, or went).
    func forget() {
        (owner, element, noElement, caret) = (nil, nil, false, nil)
        keeping += 1
        verifying += 1
        waited = nil
        expiry?.cancel()
        expiry = nil
    }

    /// `controller`'s field lost the focus: the answer asked for the focus it had (`verify`) is no longer waited for.
    /// Only the draft's own field ends that wait: another controller told it lost the focus (late, a closing popover's)
    /// has none.
    func left(by controller: AllInOneIMEInputController) {
        guard owner === controller else { return }
        verifying += 1
        waited = nil
    }

    /// The draft kept goes, whichever field has it.
    func drop(_ why: StaticString) {
        owner?.dropKeptDraft(why)
        forget()
    }

    /// `controller`'s field (`field`, of `app`) took the focus with its draft held: the element with the focus is asked
    /// once the focus settled, off the main thread, and the draft shows if it is the one it was kept for, no password
    /// field, with secure input still off; else it goes. No field told, then and now, is that one only with
    /// Accessibility allowed in an app that tells no field (`FieldInfo.tellsNoField`), or in one built on Chromium or
    /// Electron (`app.chromium`: its tree woken for the reads, Obsidian's still told none) where no element at all was
    /// told either time (`noElement`): elsewhere it is any field of the app, and so is an element told that is no text
    /// field or whose subrole wasn't read (as before 0.7.6). Not once the field was left again or the draft went
    /// meanwhile.
    func verify(_ controller: AllInOneIMEInputController, client: IMKTextInput?, field: FieldInfo, app: FieldApp) {
        verifying += 1
        waited = verifying
        let (token, box, held, read) = (verifying, WeakBox(controller), MainThreadBox(client), readers.fieldIdentity)
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + settle) {
            let now = read(app)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard token == self.verifying else {
                        // Ended by neither the field left, the draft gone nor a later wait: never left held.
                        if self.waited == token { self.drop("the answer for its field is no longer waited for") }
                        return
                    }
                    self.waited = nil
                    guard let controller = box.value, self.owner === controller else { return }
                    guard controller.session.keepsDraft else { return self.forget() }
                    // A field Accessibility never told (`element` nil) is back where it tells none again only in an app
                    // that tells no field, or one built on Chromium or Electron that told no element at all then and now,
                    // Accessibility allowed: elsewhere none told is any field (no Accessibility).
                    let silent = field.tellsNoField || app.chromium && self.noElement && !now.told
                    guard now.field == self.element, now.field != nil || silent && self.readers.trusted(),
                          now.field?.secure != true, !controller.services.secureInputActive() else {
                        return controller.dropKeptDraft("another element has the focus, or none told")
                    }
                    self.forget()
                    // Typed in again, in this activation: told as the same field should it lose the focus again.
                    self.typing = Typing(by: box, session: controller.fieldSession, told: true, element: now.field,
                                         noElement: !now.told, app: app)
                    controller.showKeptDraft(client: held.value)
                    self.watchField(of: controller)  // live again: another field of the app takes it no more
                }
            }
        }
    }

    /// Another controller's field took the focus while a draft is kept (`takeFocus`; `leaveFocus` told after it): the
    /// element with the focus is asked once the focus settled, off the main thread, and the draft goes if it is a text
    /// field of the draft's app other than the one it was kept for (a password field too); where the app of either
    /// isn't told (a test's), any other text field. Another app's text field (`⌘Tab` to an editor, a page's field)
    /// says nothing of the draft's, nor does no text field told (an app with none, a page that doesn't tell its
    /// fields): it stays kept and shows only in its own field (`verify`), unless a key is typed in the other app
    /// (`withKeptDraftHeld`). Not once that controller's field was left, or the draft went meanwhile. `app`: that field's,
    /// its element asked of.
    func watchFocus(of controller: AllInOneIMEInputController, app: FieldApp) {
        let (draft, box, session, read) = (keeping, WeakBox(controller), controller.fieldSession, readers.fieldIdentity)
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + settle) {
            let now = read(app).field
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard draft == self.keeping, let controller = box.value, controller.fieldSession == session,
                          let kept = self.element, let now, now != kept else { return }  // none told for it: not comparable
                    if let told = now.process, let own = kept.process, told != own { return }  // another app's field
                    self.drop("another field took the focus")
                }
            }
        }
    }

    /// What ends a kept draft without its field, watched from the first one kept: another input source selected (any),
    /// the session switched away from, the screen locked, the displays or the Mac asleep.
    private func watch() {
        guard observers.isEmpty else { return }
        let drop: @Sendable (StaticString) -> @Sendable (Notification) -> Void = { why in
            { _ in MainActor.assumeIsolated { DraftKeeper.shared.drop(why) } }
        }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.willSleepNotification] {
            observers.append(workspace.addObserver(forName: name, object: nil, queue: .main, using: drop("the screen or the Mac sleeps")))
        }
        let distributed = readers.distributed
        observers.append(distributed.addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main,
                                                 using: drop("the screen locked")))
        // The system tells this on an app switch too, with our source still selected (#200): only another one ends it.
        observers.append(distributed.addObserver(forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
                                                 object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                let keeper = DraftKeeper.shared
                if !keeper.readers.sourceIsOurs() { keeper.drop("another input source selected") }
            }
        })
    }
}
