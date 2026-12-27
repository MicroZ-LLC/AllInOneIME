import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Carbon
import InputMethodKit

extension AllInOneIMEInputController {
    @MainActor
    func leaveFocus(client: IMKTextInput?) {
        let keeper = DraftKeeper.shared
        let keptBefore = session.keepsDraft && keeper.owner === self
        leaveField(.blur, client: client, insertingRest: false)
        keeper.left(by: self)
        guard session.keepsDraft, !keptBefore else { return }
        if !keeper.readers.sourceIsOurs() { return dropKeptDraft("another input source") }
        guard let element = keeper.elementTypedIn(by: self) else { return dropKeptDraft("the field can't be told again") }
        keeper.keep(for: self, element: element, caret: client?.selectedRange())
        log.notice("the focus lost while composing: what is being typed is kept for the field")
        if let other = Self.activeController, other !== self { keeper.watchFocus(of: other, app: other.fieldApp) }
    }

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
                now.location != NSNotFound, !NSEqualRanges(left, now)
            {
                dropKeptDraft("the caret is elsewhere: another field of the app")
            } else if keeper.needsKnownCaret(fieldApp(field.app)), !keeper.caretIsKnownAndSame(as: client?.selectedRange()) {
                dropKeptDraft("no element is told and the caret is not known to be the same")
            } else {
                session.holdKeptDraft()
                keeper.verify(self, client: client, field: field, app: fieldApp(field.app))
            }
        }
        apply(session.handle(.focus(field)).outputs, client: client)
    }

    @MainActor
    func dropKeptDraft(_ why: StaticString) {
        if DraftKeeper.shared.owner === self { DraftKeeper.shared.forget() }
        guard session.keepsDraft else { return }
        log.notice("the kept draft is dropped (\(why, privacy: .public))")
        apply(session.handle(.cancel).outputs, client: nil)
    }

    @MainActor
    func showKeptDraft(client: IMKTextInput?) {
        log.notice("back in the field: the kept draft shows again")
        apply(session.releaseKeptDraft(), client: client)
    }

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

    @MainActor
    func draftStarted() {
        guard clientOverride == nil else { return }
        DraftKeeper.shared.typedIn(by: self)
    }

    @MainActor
    var fieldApp: FieldApp { fieldApp(activeApp ?? appID) }

    @MainActor
    func fieldApp(_ app: String?) -> FieldApp {
        FieldApp(id: app, chromium: wakesTree(app), chromiumPage: isChromiumPage(app))
    }

    @MainActor
    func isChromiumPage(_ app: String?) -> Bool {
        guard let app, chromiumApp(app), !electronApp(app) else { return false }
        return !ChromiumApps.isBrowser(app) && !Self.chromiumApps.isWebViewHost(app)
    }

    @MainActor
    func wakesTree(_ app: String?) -> Bool { electronApp(app) && !FieldInfo(app: app).tellsNoField }

    @MainActor
    func hidePanelIfOwned() {
        let panel = CandidatePanel.shared
        if panel.owner == nil || panel.owner === self {
            panel.hide()
        }
    }
}

struct FieldIdentity: Equatable, @unchecked Sendable {
    let element: CFTypeRef
    var secure = false
    var process: pid_t?

    static func == (a: FieldIdentity, b: FieldIdentity) -> Bool { CFEqual(a.element, b.element) }
}

struct FieldRead: Sendable {
    var field: FieldIdentity?
    var told: Bool
    var place: FieldPlace?
}

struct FieldApp: Sendable {
    var id: String?
    var chromium = false
    var chromiumPage = false
}

struct DraftKeeperReaders {
    var fieldIdentity: @Sendable (FieldApp) -> FieldRead = { FocusedField.identity(in: $0.id, chromium: $0.chromium) }
    var identity: @Sendable () -> FieldIdentity? {
        get { { [fieldIdentity] in fieldIdentity(FieldApp()).field } }
        set {
            fieldIdentity = { _ in
                let field = newValue()
                return FieldRead(field: field, told: field != nil)
            }
        }
    }
    var pane: @Sendable (FieldRead, FieldApp) -> AgentPane = { AgentFieldAccess.pane(of: $0, in: $1.id) }
    var sourceIsOurs: @MainActor () -> Bool = { InputSourceRegistrar.currentSourceID() == InputSourceRegistrar.sourceID }
    var trusted: @MainActor () -> Bool = { AXIsProcessTrusted() }
    var frontmostProcess: @Sendable () -> pid_t? = { NSWorkspace.shared.frontmostApplication?.processIdentifier }
    var clickedProcess: @MainActor (CGPoint) -> pid_t? = { ClickedApp.process(at: $0) }
    var distributed: NotificationCenter = DistributedNotificationCenter.default()
}

struct TypedIn {
    let identity: FieldIdentity?
    var pane = AgentPane.unknown
    var noElement = false
    var front: pid_t?
}

@MainActor
final class DraftKeeper {
    static let shared = DraftKeeper()

    var readers = DraftKeeperReaders()
    var life = InputSession.keptDraftLife
    var settle: TimeInterval = 0.1
    var poll: TimeInterval = 0.12

    private(set) weak var owner: AllInOneIMEInputController?
    private(set) var element: FieldIdentity?
    private(set) var noElement = false
    private(set) var caret: NSRange?
    private var keeping = 0
    var verifying = 0
    private var waited: Int?
    private var typing: Typing?
    private struct Typing {
        let by: WeakBox<AllInOneIMEInputController>
        let session: Int
        var told: Bool
        var element: FieldIdentity?
        var pane = AgentPane.unknown
        var noElement = false
        let app: FieldApp
        var front: pid_t?
    }
    private var expiry: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []
    private var watching = 0

    func typedIn(by controller: AllInOneIMEInputController) {
        let (box, session, app) = (WeakBox(controller), controller.fieldSession, controller.fieldApp)
        let (read, pane) = (readers.fieldIdentity, readers.pane)
        let caretBeforeMarkedText = caretMayNameTheField(app) ? controller.client()?.selectedRange() : nil
        typing = Typing(by: box, session: session, told: false, element: nil, app: app)
        watching += 1
        DispatchQueue.global(qos: .userInitiated).async {
            let read = read(app), pane = pane(read, app)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let controller = box.value, controller.fieldSession == session,
                        let typing = self.typing, typing.by === box
                    else { return }
                    self.typing?.told = true
                    self.typing?.element = read.field
                    self.typing?.pane = pane
                    self.typing?.noElement = !read.told
                    controller.tellField(read, in: app, caret: caretBeforeMarkedText)
                    self.typing?.front = self.readers.frontmostProcess()
                    self.watchField(of: controller)
                }
            }
        }
    }

    private func watchField(of controller: AllInOneIMEInputController) {
        guard let typing, let element = typing.element, typing.by.value === controller else { return }
        watching += 1
        askAgain(
            Watch(
                token: watching, by: WeakBox(controller), session: controller.fieldSession, element: element,
                front: typing.front, app: typing.app))
    }

    private struct Watch: Sendable {
        let token: Int
        let by: WeakBox<AllInOneIMEInputController>
        let session: Int
        let element: FieldIdentity
        let front: pid_t?
        let app: FieldApp
    }

    private func live(_ watch: Watch) -> AllInOneIMEInputController? {
        guard watch.token == watching, let controller = watch.by.value, controller.fieldSession == watch.session,
            controller.composer.isComposing, !controller.session.keepsDraft
        else { return nil }
        return controller
    }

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

    func elementTypedIn(by controller: AllInOneIMEInputController) -> TypedIn? {
        guard let typing, typing.by.value === controller, typing.session == controller.fieldSession, typing.told,
            typing.element?.secure != true
        else { return nil }
        return TypedIn(identity: typing.element, pane: typing.pane, noElement: typing.noElement, front: typing.front)
    }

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

    private func isSilent(_ field: FieldInfo, _ app: FieldApp, noElement: Bool, told: Bool) -> Bool {
        field.tellsNoField || (app.chromium || app.chromiumPage) && noElement && !told
    }

    func caretMayNameTheField(_ app: FieldApp) -> Bool {
        isSilent(FieldInfo(app: app.id), app, noElement: true, told: false) && readers.trusted()
    }

    func needsKnownCaret(_ app: FieldApp) -> Bool {
        noElement && app.chromiumPage && !FieldInfo(app: app.id).tellsNoField
    }

    func caretIsKnownAndSame(as now: NSRange?) -> Bool {
        guard let left = caret, let now, left.location != NSNotFound, now.location != NSNotFound else { return false }
        return NSEqualRanges(left, now)
    }

    var keepsDraftOfAppInFront: Bool {
        guard owner != nil else { return false }
        return element?.process == nil || element?.process == readers.frontmostProcess()
    }

    func forget() {
        (owner, element, noElement, caret) = (nil, nil, false, nil)
        keeping += 1
        verifying += 1
        waited = nil
        expiry?.cancel()
        expiry = nil
    }

    func left(by controller: AllInOneIMEInputController) {
        guard owner === controller else { return }
        verifying += 1
        waited = nil
    }

    func drop(_ why: StaticString) {
        owner?.dropKeptDraft(why)
        forget()
    }

    func verify(_ controller: AllInOneIMEInputController, client: IMKTextInput?, field: FieldInfo, app: FieldApp) {
        verifying += 1
        waited = verifying
        let (token, box, held) = (verifying, WeakBox(controller), MainThreadBox(client))
        let (read, pane) = (readers.fieldIdentity, readers.pane)
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + settle) {
            let now = read(app), pane = pane(now, app)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard token == self.verifying else {
                        if self.waited == token { self.drop("the answer for its field is no longer waited for") }
                        return
                    }
                    self.waited = nil
                    guard let controller = box.value, self.owner === controller else { return }
                    guard controller.session.keepsDraft else { return self.forget() }
                    let silent = self.isSilent(field, app, noElement: self.noElement, told: now.told)
                    if silent, self.needsKnownCaret(app), !self.caretIsKnownAndSame(as: held.value?.selectedRange()) {
                        return controller.dropKeptDraft("no element is told and the caret is not known to be the same")
                    }
                    guard now.field == self.element, now.field != nil || silent && self.readers.trusted(),
                        now.field?.secure != true, !controller.services.secureInputActive()
                    else {
                        return controller.dropKeptDraft("another element has the focus, or none told")
                    }
                    let keptCaret = self.caret
                    self.forget()
                    self.typing = Typing(
                        by: box, session: controller.fieldSession, told: true, element: now.field, pane: pane,
                        noElement: !now.told, app: app, front: self.readers.frontmostProcess())
                    controller.showKeptDraft(client: held.value)
                    controller.tellField(now, in: app, caret: keptCaret)
                    self.watchField(of: controller)
                }
            }
        }
    }

    func watchFocus(of controller: AllInOneIMEInputController, app: FieldApp) {
        let (draft, box, session, read) = (keeping, WeakBox(controller), controller.fieldSession, readers.fieldIdentity)
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + settle) {
            let now = read(app).field
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard draft == self.keeping, let controller = box.value, controller.fieldSession == session,
                        let kept = self.element, let now, now != kept
                    else { return }
                    if let told = now.process, let own = kept.process, told != own { return }
                    self.drop("another field took the focus")
                }
            }
        }
    }

    private func watch() {
        guard observers.isEmpty else { return }
        let distributed = readers.distributed
        observers = MacAway.observe(distributed: distributed) { DraftKeeper.shared.drop($0) }
        observers.append(
            distributed.addObserver(
                forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
                object: nil, queue: .main
            ) { _ in
                MainActor.assumeIsolated {
                    let keeper = DraftKeeper.shared
                    if !keeper.readers.sourceIsOurs() { keeper.drop("another input source selected") }
                }
            })
    }
}
