import AllInOneIMECore
import AllInOneIMEMac
import AppKit

struct AgentFieldReaders: Sendable {
    var focused: @Sendable (_ app: String) -> FieldIdentity? = { app in
        FocusedField.element(in: app, chromium: true).map { FieldIdentity(element: $0) }
    }
    var read: @Sendable (FieldIdentity, _ app: String, _ inFront: Bool) -> AgentField? = { AgentFieldAccess.read($0, app: $1, inFront: $2) }
    var write: @Sendable (_ text: String, FieldIdentity, _ over: AgentField) -> Bool = { AgentFieldAccess.write($0, in: $1, over: $2) }
    var frontmost: @MainActor () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    var composing: @MainActor () -> Bool = { AllInOneIMEInputController.activeController?.composer.isComposing == true }
    var secureInput: @MainActor () -> Bool = { SecureInput.isOn }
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
        return AgentField(app: app, place: FocusedField.place(of: element), text: text, inFront: inFront)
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
        if seen.inFront {
            var end = CFRange(location: text.utf16.count, length: 0)
            if let caret = AXValueCreate(.cfRange, &end) {
                AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, caret)
            }
        }
        return true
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
    private var observer: NSObjectProtocol?

    var isWatching: Bool { timer != nil }

    func keep(_ place: AgentPlace, typedBy controller: AllInOneIMEInputController?) -> (@Sendable (String) -> Void)? {
        guard let controller, let field = DraftKeeper.shared.elementTypedIn(by: controller)?.identity else { return nil }
        return keep(place, in: field)
    }

    func keep(_ place: AgentPlace, in field: FieldIdentity) -> @Sendable (String) -> Void {
        { id in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self.began(id, at: place, in: field) }
            }
        }
    }

    func began(_ id: String, at place: AgentPlace, in field: FieldIdentity) {
        returns.began(id, at: place, now: Date())
        fields[id] = field
        log.notice("task \(id, privacy: .public): its result goes back to the box it was asked in")
        watch()
        Task { await look() }
    }

    func ended(_ id: String, reply: String?, succeeded: Bool) async -> Outcome {
        guard returns.ended(id, reply: reply, succeeded: succeeded) else {
            forgetOthers()
            return .notKept
        }
        await look()
        return returns.isPut(id) || !returns.ids.contains(id) ? .put : .waiting
    }

    func look() async {
        while let looking { await looking.value }
        let task = Task {
            await self.lookOnce()
            self.looking = nil
        }
        looking = task
        await task.value
    }

    private func lookOnce() async {
        returns.expire(now: Date())
        for app in returns.apps where !readers.secureInput() {
            let (inFront, readers, held) = (self.readers.frontmost() == app, self.readers, Array(fields.values))
            let seen = await Task.detached(priority: .utility) { () -> [Seen] in
                let focused = inFront ? readers.focused(app) : nil
                return Self.distinct([focused].compactMap { $0 } + held).compactMap { field in
                    readers.read(field, app, inFront).map { Seen(field: field, told: $0) }
                }
            }.value
            for one in seen { await settle(one) }
        }
        forgetOthers()
    }

    private struct Seen: Sendable {
        let field: FieldIdentity
        var told: AgentField
    }

    private func settle(_ seen: Seen) async {
        var told = seen.told
        guard (readers.frontmost() == told.app) == told.inFront else { return }
        told.composing = told.inFront && readers.composing()
        guard let draft = returns.draft(for: told) else { return }
        let (write, over) = (readers.write, told)
        let wrote = await Task.detached(priority: .utility) { write(draft.text, seen.field, over) }.value
        returns.put(draft, wrote: wrote)
        log.notice("task \(draft.id, privacy: .public): its result \(wrote ? "put in its box" : "not taken by its box", privacy: .public) (\(draft.text.count, privacy: .public) chars, \(told.inFront ? "in front" : "behind", privacy: .public))")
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
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observer = nil
    }

    private func watch() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.lookIfInFront() }
        }
        observer = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                                    object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.lookIfInFront() }
        }
    }

    private func lookIfInFront() {
        guard looking == nil, let app = readers.frontmost(), returns.apps.contains(app) else { return }
        Task { await look() }
    }
}
