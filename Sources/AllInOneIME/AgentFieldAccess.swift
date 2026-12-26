import AllInOneIMECore
import AllInOneIMEMac
import AppKit

struct AgentFieldReaders: Sendable {
    var focused: @Sendable (_ app: String) -> FieldIdentity? = { app in
        FocusedField.element(in: app, chromium: true).map { FieldIdentity(element: $0) }
    }
    var read: @Sendable (FieldIdentity, _ app: String, _ inFront: Bool) -> AgentField? = { AgentFieldAccess.read($0, app: $1, inFront: $2) }
    var text: @Sendable (FieldIdentity) -> String? = { AgentFieldAccess.text(in: $0) }
    var write: @Sendable (_ text: String, FieldIdentity) -> Bool = { AgentFieldAccess.write($0, in: $1) }
    var moveCaret: @Sendable (FieldIdentity, _ offset: Int) -> Void = { AgentFieldAccess.moveCaret(in: $0, to: $1) }
    var frontmost: @MainActor () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    var composing: @MainActor () -> Bool = { AllInOneIMEInputController.activeController?.composer.isComposing == true }
    var insertsOnReturn: @MainActor () -> Bool = {
        AllInOneIMEInputController.activeController?.composer.isComposing == true || CandidatePanel.shared.isShowing
    }
    var secureInput: @MainActor () -> Bool = { SecureInput.isOn }
    var usedWithin: @Sendable (_ seconds: TimeInterval) -> Bool = { RecentInput.shared.used([.button, .key], within: $0) }
    var now: @MainActor () -> Date = { Date() }
    var filled: @MainActor () -> Void = { AllInOneIMEInputController.activeController?.received(.textPutInWithoutKey) }

    func hasFocus(_ field: FieldIdentity, in app: String) -> Bool { focused(app) == field }

    enum Writing { case taken, refused, notNow }

    func writeIfFree(_ draft: String, _ field: FieldIdentity, asSeen seen: AgentField, at start: TimeInterval) -> Writing {
        guard let now = read(field, seen.app, seen.inFront), now.place == seen.place, now.pane == seen.pane, !now.secure,
              text(field).map(AgentField.isEmpty) == true, !wasUsed(since: start) else { return .notNow }
        return write(draft, field) ? .taken : .refused
    }

    func wasUsed(since start: TimeInterval) -> Bool { usedWithin(ProcessInfo.processInfo.systemUptime - start) }
}

enum AgentFieldAccess {
    static func read(_ field: FieldIdentity, app: String, inFront: Bool) -> AgentField? {
        guard AXIsProcessTrusted(), CFGetTypeID(field.element) == AXUIElementGetTypeID() else { return nil }
        let element = unsafeDowncast(field.element, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, 0.5)
        var role: CFTypeRef?, subrole: CFTypeRef?
        let roleRead = AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        let subroleRead = AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        guard let told = FocusedField.identity(of: element, role: (roleRead, role), subrole: (subroleRead, subrole)) else { return nil }
        guard !told.secure else { return AgentField(app: app, place: nil, pane: .unknown, text: nil, secure: true, inFront: inFront) }
        return AgentField(app: app, place: FocusedField.place(of: element), pane: AgentPane(holders: holders(of: element)),
                          text: value(of: element, kAXValueAttribute) as? String, inFront: inFront, selected: selected(in: element))
    }

    private static func value(of element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    static func pane(of read: FieldRead, in app: String?) -> AgentPane {
        guard AgentPlace(app: app, place: read.place) != nil, let field = read.field, !field.secure,
              CFGetTypeID(field.element) == AXUIElementGetTypeID() else { return .unknown }
        return AgentPane(holders: holders(of: unsafeDowncast(field.element, to: AXUIElement.self)))
    }

    private static func holders(of element: AXUIElement) -> [AgentPane.Holder] {
        var holders: [AgentPane.Holder] = []
        var inside = element
        while holders.count < AgentPane.holdersToRead, let parent = value(of: inside, kAXParentAttribute),
              CFGetTypeID(parent) == AXUIElementGetTypeID() {
            inside = unsafeDowncast(parent, to: AXUIElement.self)
            AXUIElementSetMessagingTimeout(inside, 0.5)
            holders.append(AgentPane.Holder(id: value(of: inside, "AXDOMIdentifier") as? String ?? "",
                                            classes: value(of: inside, "AXDOMClassList") as? [String] ?? [],
                                            page: value(of: inside, kAXURLAttribute) as? URL))
            if holders.last?.page != nil { break }
        }
        return holders
    }

    private static func selected(in element: AXUIElement) -> Range<Int>? {
        var range = CFRange()
        guard let value = value(of: element, kAXSelectedTextRangeAttribute), CFGetTypeID(value) == AXValueGetTypeID(),
              AXValueGetValue(unsafeDowncast(value, to: AXValue.self), .cfRange, &range), range.location >= 0, range.length >= 0
        else { return nil }
        return range.location..<range.location + range.length
    }

    static func text(in field: FieldIdentity) -> String? {
        guard CFGetTypeID(field.element) == AXUIElementGetTypeID() else { return nil }
        return value(of: unsafeDowncast(field.element, to: AXUIElement.self), kAXValueAttribute) as? String
    }

    static func write(_ text: String, in field: FieldIdentity) -> Bool {
        guard CFGetTypeID(field.element) == AXUIElementGetTypeID() else { return false }
        let element = unsafeDowncast(field.element, to: AXUIElement.self)
        let result = AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, text as CFString)
        if result != .success { log.notice("a task's result: the box answered \(result.rawValue, privacy: .public)") }
        return mayHaveTaken(result)
    }

    static func mayHaveTaken(_ answer: AXError) -> Bool { answer == .success || answer == .cannotComplete }

    static func moveCaret(in field: FieldIdentity, to offset: Int) {
        var place = CFRange(location: offset, length: 0)
        guard CFGetTypeID(field.element) == AXUIElementGetTypeID(), let caret = AXValueCreate(.cfRange, &place) else { return }
        let element = unsafeDowncast(field.element, to: AXUIElement.self)
        AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, caret)
    }
}
