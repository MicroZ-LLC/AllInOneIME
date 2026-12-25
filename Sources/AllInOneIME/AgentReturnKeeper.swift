import AllInOneIMECore
import AllInOneIMEMac
import AppKit

struct AgentFieldReaders: Sendable {
    var focused: @Sendable (_ app: String) -> FieldIdentity? = { app in
        FocusedField.element(in: app, chromium: true).map { FieldIdentity(element: $0) }
    }
    var read: @Sendable (FieldIdentity, _ app: String, _ inFront: Bool) -> AgentField? = { AgentFieldAccess.read($0, app: $1, inFront: $2) }
    var write: @Sendable (_ text: String, FieldIdentity, _ over: AgentField) -> Bool = { AgentFieldAccess.write($0, in: $1, over: $2) }
    var moveCaret: @Sendable (FieldIdentity, _ offset: Int) -> Void = { AgentFieldAccess.moveCaret(in: $0, to: $1) }
    var frontmost: @MainActor () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    var composing: @MainActor () -> Bool = { AllInOneIMEInputController.activeController?.composer.isComposing == true }
    var secureInput: @MainActor () -> Bool = { SecureInput.isOn }
    var filled: @MainActor () -> Void = { AllInOneIMEInputController.activeController?.received(.textPutInWithoutKey) }
}

enum AgentFieldAccess {
    static func read(_ field: FieldIdentity, app: String, inFront: Bool) -> AgentField? {
        guard AXIsProcessTrusted(), CFGetTypeID(field.element) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeDowncast(field.element, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, 0.5)
        var role: CFTypeRef?, subrole: CFTypeRef?, value: CFTypeRef?
        let roleRead = AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        let subroleRead = AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        guard let told = FocusedField.identity(of: element, role: (roleRead, role), subrole: (subroleRead, subrole)) else { return nil }
        guard !told.secure else { return AgentField(app: app, place: nil, text: nil, secure: true, inFront: inFront) }
        let text = AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &value) == .success ? value as? String : nil
        return AgentField(app: app, place: FocusedField.place(of: element), text: text, inFront: inFront, selected: selected(in: element))
    }

    private static func selected(in element: AXUIElement) -> Range<Int>? {
        var value: CFTypeRef?, range = CFRange()
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID(),
              AXValueGetValue(unsafeDowncast(value, to: AXValue.self), .cfRange, &range), range.location >= 0, range.length >= 0
        else { return nil }
        return range.location..<range.location + range.length
    }

    static func write(_ text: String, in field: FieldIdentity, over seen: AgentField) -> Bool {
        guard let now = read(field, app: seen.app, inFront: seen.inFront), now.place == seen.place, now.secure == false,
              let there = now.text, AgentField.isEmpty(there), !SecureInput.isOn else { return false }
        let element = unsafeDowncast(field.element, to: AXUIElement.self)
        let result = AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, text as CFString)
        guard result == .success else {
            log.notice("a task's result: the box didn't take it (\(result.rawValue, privacy: .public))")
            return false
        }
        return true
    }

    static func moveCaret(in field: FieldIdentity, to offset: Int) {
        var place = CFRange(location: offset, length: 0)
        guard CFGetTypeID(field.element) == AXUIElementGetTypeID(), let caret = AXValueCreate(.cfRange, &place) else { return }
        let element = unsafeDowncast(field.element, to: AXUIElement.self)
        AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, caret)
    }
}

@MainActor
final class AgentReturnKeeper {
    static let shared = AgentReturnKeeper()

    enum Outcome { case put, waiting, notKept }

    var readers = AgentFieldReaders()
    var interval: TimeInterval = 2
    private var returns = AgentReturns()
    private var fields: [String: FieldIdentity] = [:]
    private var looking: Task<Void, Never>?
    private var timer: Timer?
    private var keysTyped = 0
    private var observers: [NSObjectProtocol] = []

    var isWatching: Bool { timer != nil }

    func keep(_ place: AgentPlace, typedBy controller: AllInOneIMEInputController?) -> (@Sendable (String) -> Void)? {
        guard let controller, let field = DraftKeeper.shared.elementTypedIn(by: controller)?.identity else { return nil }
        return keep(place, in: field)
    }

    func keep(_ place: AgentPlace, in field: FieldIdentity) -> @Sendable (String) -> Void {
        let token = UUID().uuidString
        returns.asked(token, at: place, now: Date())
        fields[token] = field
        watch()
        Task { await look() }
        return { id in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.began(id, asked: token, at: place, in: field) }
            }
        }
    }

    func began(_ id: String, asked token: String? = nil, at place: AgentPlace, in field: FieldIdentity) {
        returns.began(id, asked: token, at: place, now: Date())
        fields[id] = field
        log.notice("task \(id, privacy: .public): its result goes back to the box it was asked in (box seen empty: \(self.returns.wasEmptyWhenLeft(id), privacy: .public))")
        watch()
        Task { await look() }
    }

    func ended(_ id: String, reply: String?, succeeded: Bool) async -> Outcome {
        guard returns.ended(id, reply: reply, succeeded: succeeded) else {
            forgetOthers()
            return .notKept
        }
        await look()
        guard returns.ids.contains(id), !returns.isPut(id) else { return .put }
        log.notice("task \(id, privacy: .public): its result waits for its box (box empty when left: \(self.returns.wasEmptyWhenLeft(id), privacy: .public))")
        return .waiting
    }

    func typed(_ key: UInt16) {
        guard !returns.isEmpty, !Self.returnKeys.contains(key), let app = readers.frontmost() else { return }
        keysTyped += 1
        returns.typed(in: app)
    }

    private static let returnKeys: Set<UInt16> = [36, 76]

    func look() async { await inTurn { await self.lookOnce() } }

    func left(_ app: String) async {
        await inTurn {
            for seen in await self.read(Array(self.fields.values), in: app, inFront: false) { self.returns.left(seen.told) }
        }
    }

    private func inTurn(_ work: @escaping @MainActor () async -> Void) async {
        while let looking { await looking.value }
        let task = Task {
            await work()
            self.looking = nil
        }
        looking = task
        await task.value
    }

    private func lookOnce() async {
        returns.expire(now: Date())
        for app in returns.apps where !readers.secureInput() {
            let inFront = readers.frontmost() == app
            let (composing, before) = (inFront && readers.composing(), keysTyped)
            for var seen in await read(Array(fields.values), in: app, inFront: inFront) {
                seen.told.composing = composing || inFront && keysTyped != before
                await settle(seen)
            }
        }
        forgetOthers()
    }

    private func read(_ held: [FieldIdentity], in app: String, inFront: Bool) async -> [Seen] {
        let readers = readers
        return await Task.detached(priority: .userInitiated) { () -> [Seen] in
            let focused = inFront ? readers.focused(app) : nil
            return Self.distinct([focused].compactMap { $0 } + held).compactMap { field in
                readers.read(field, app, inFront).map { Seen(field: field, told: $0) }
            }
        }.value
    }

    private struct Seen: Sendable {
        let field: FieldIdentity
        var told: AgentField
    }

    private func settle(_ seen: Seen) async {
        var told = seen.told
        let inFront = readers.frontmost() == told.app
        guard inFront == told.inFront else {
            if told.inFront { returns.sawInFront(told) }
            return
        }
        told.composing = told.composing || inFront && readers.composing()
        guard let draft = returns.draft(for: told) else { return }
        let (write, over) = (readers.write, told)
        let wrote = await Task.detached(priority: .utility) { write(draft.text, seen.field, over) }.value
        returns.put(draft, wrote: wrote)
        if wrote {
            if readers.frontmost() == told.app { readers.filled() }
            await putCaretBehindResult(in: seen)
        }
        log.notice("task \(draft.id, privacy: .public): its result \(wrote ? "put in its box" : "not taken by its box", privacy: .public) (\(draft.text.count, privacy: .public) chars, \(told.inFront ? "in front" : "behind", privacy: .public))")
    }

    private static let caretLooks: [Duration] = [.milliseconds(50), .milliseconds(100), .milliseconds(200), .milliseconds(400), .milliseconds(400)]

    private func putCaretBehindResult(in box: Seen) async {
        let readers = readers
        for pause in Self.caretLooks {
            try? await Task.sleep(for: pause)
            let isSettled = await Task.detached(priority: .userInitiated) { () -> Bool in
                switch readers.read(box.field, box.told.app, box.told.inFront)?.caretMove(sincePutIn: box.told) {
                case .stays: return true
                case nil, .notYet: return false
                case let .to(end):
                    readers.moveCaret(box.field, end)
                    return false
                }
            }.value
            if isSettled { return }
        }
        log.notice("a task's result: the caret didn't stay behind it")
    }

    private nonisolated static func distinct(_ fields: [FieldIdentity]) -> [FieldIdentity] {
        fields.reduce(into: []) { kept, field in
            if !kept.contains(field) { kept.append(field) }
        }
    }

    private func forgetOthers() {
        fields = fields.filter { returns.ids.contains($0.key) }
        guard returns.isEmpty else { return }
        timer?.invalidate()
        timer = nil
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
    }

    private func watch() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.lookIfInFront() }
        }
        let center = NSWorkspace.shared.notificationCenter
        observers = [center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.lookIfInFront() }
        }, center.addObserver(forName: NSWorkspace.didDeactivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated { self?.lookAtWhatWasLeft(in: app) }
        }]
    }

    private func lookAtWhatWasLeft(in app: String?) {
        guard let app = app?.lowercased(), let kept = returns.apps.first(where: { $0.lowercased() == app }) else { return }
        Task { await left(kept) }
    }

    private func lookIfInFront() {
        guard looking == nil, let app = readers.frontmost(), returns.apps.contains(app) else { return }
        Task { await look() }
    }
}
