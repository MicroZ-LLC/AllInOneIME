import AllInOneIMECore
import AllInOneIMEMac
import AppKit

struct AgentFieldReaders: Sendable {
    var focused: @Sendable (_ app: String) -> FieldIdentity? = { app in
        FocusedField.element(in: app, chromium: true).map { FieldIdentity(element: $0) }
    }
    var read: @Sendable (FieldIdentity, _ app: String, _ inFront: Bool) -> AgentField? = { AgentFieldAccess.read($0, app: $1, inFront: $2) }
    var text: @Sendable (FieldIdentity) -> String? = { AgentFieldAccess.text(in: $0) }
    var takesLines: @Sendable (FieldIdentity) -> Bool = { AgentFieldAccess.takesLines($0) }
    var written: @Sendable (_ draft: String, FieldIdentity) -> String = { draft, _ in AgentBoxContent.written(draft) }
    var write: @Sendable (_ text: String, FieldIdentity) -> Bool = { AgentFieldAccess.write($0, in: $1) }
    var insert: @Sendable (_ text: String, FieldIdentity) -> Bool = { AgentFieldAccess.insert($0, in: $1) }
    var end: @Sendable (FieldIdentity, _ told: Int) -> Int = { AgentFieldAccess.end(of: $0, told: $1) }
    var moveCaret: @Sendable (FieldIdentity, _ offset: Int) -> Void = { AgentFieldAccess.moveCaret(in: $0, to: $1) }
    var frontmost: @MainActor () -> String? = { NSWorkspace.shared.frontmostApplication?.bundleIdentifier }
    var composing: @MainActor () -> Bool = {
        AllInOneIMEInputController.activeController?.composer.isComposing == true || DraftKeeper.shared.keepsDraftOfAppInFront
    }
    var insertsOnReturn: @MainActor () -> Bool = {
        AllInOneIMEInputController.activeController?.composer.isComposing == true || CandidatePanel.shared.isShowing
    }
    var secureInput: @MainActor () -> Bool = { SecureInput.isOn }
    var usedWithin: @Sendable (_ seconds: TimeInterval) -> Bool = { RecentInput.shared.wasLastUsed([.button, .key], within: $0) }
    var pressedWithin: @Sendable (_ seconds: TimeInterval) -> Bool = { RecentInput.shared.wasLastUsed([.press, .key], within: $0) }
    var now: @MainActor () -> Date = { Date() }
    var filled: @MainActor () -> Void = { AllInOneIMEInputController.activeController?.received(.textPutInWithoutKey) }

    func hasFocus(_ field: FieldIdentity, in app: String) -> Bool { focused(app) == field }

    enum Writing { case taken, refused, notNow, untold, overtaken }

    func writeIfFree(_ draft: String, _ field: FieldIdentity, asSeen seen: AgentField, at start: TimeInterval,
                     asking isTheLastWord: (@Sendable () -> Bool?)? = nil) -> Writing {
        func isEmpty(_ text: String?) -> Bool { text.map(AgentField.isEmpty) == true }
        func isFreeInItsChat() -> Bool {
            guard let now = read(field, seen.app, seen.inFront) else { return false }
            return now.place == seen.place && now.pane == seen.pane && !now.secure && isEmpty(now.text)
        }
        guard isFreeInItsChat() else { return .notNow }
        let asked = ProcessInfo.processInfo.systemUptime
        if let isTheLastWord {
            guard let answer = isTheLastWord() else { return .untold }
            guard answer else { return .overtaken }
            guard isFreeInItsChat() else { return .notNow }
        }
        guard isEmpty(text(field)), !wasUsed(since: start), !Task.isCancelled else { return .notNow }
        guard isTheLastWord == nil || ProcessInfo.processInfo.systemUptime - asked < Self.answerStaysTrue else { return .untold }
        return write(written(draft, field), field) ? .taken : .refused
    }

    static let answerStaysTrue: TimeInterval = 0.5

    func wasUsed(since start: TimeInterval) -> Bool { usedWithin(ProcessInfo.processInfo.systemUptime - start) }

    func wasPressed(since start: TimeInterval) -> Bool { pressedWithin(ProcessInfo.processInfo.systemUptime - start) }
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
                          text: text(of: element), inFront: inFront, selected: selected(in: element))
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
              AXValueGetValue(unsafeDowncast(value, to: AXValue.self), .cfRange, &range) else { return nil }
        return selected(from: range)
    }

    static func selected(from range: CFRange) -> Range<Int>? {
        let end = range.location.addingReportingOverflow(range.length)
        guard range.location >= 0, range.length >= 0, !end.overflow else { return nil }
        return range.location..<end.partialValue
    }

    static func text(in field: FieldIdentity) -> String? {
        guard CFGetTypeID(field.element) == AXUIElementGetTypeID() else { return nil }
        return text(of: unsafeDowncast(field.element, to: AXUIElement.self))
    }

    private static func text(of element: AXUIElement) -> String? {
        guard let text = value(of: element, kAXValueAttribute) as? String else { return nil }
        return AgentBoxContent.isLeftOut(of: text) ? content(of: element)?.told(text) : text
    }

    private static func content(of element: AXUIElement) -> AgentBoxContent? {
        AgentBoxContent(of: element, kind: { kind(of: $0) }, inside: { children(of: $0) })
    }

    private static func children(of element: AXUIElement) -> [AXUIElement]? {
        var children: CFTypeRef?
        switch AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &children) {
        case .success: return children as? [AXUIElement]
        case .noValue, .attributeUnsupported: return []
        default: return nil
        }
    }

    private static func kind(of element: AXUIElement) -> AgentBoxContent.Kind? {
        AXUIElementSetMessagingTimeout(element, 0.5)
        guard let role = value(of: element, kAXRoleAttribute) as? String else { return nil }
        switch role {
        case kAXStaticTextRole: return (value(of: element, kAXValueAttribute) as? String).map { .text($0) }
        case kAXImageRole: return .image
        default: return .holder
        }
    }

    static func write(_ text: String, in field: FieldIdentity) -> Bool {
        guard CFGetTypeID(field.element) == AXUIElementGetTypeID() else { return false }
        let element = unsafeDowncast(field.element, to: AXUIElement.self)
        let result = AXUIElementSetAttributeValue(element, kAXValueAttribute as CFString, text as CFString)
        if result != .success { log.notice("a task's result: the box answered \(result.rawValue, privacy: .public)") }
        return mayHaveTaken(result)
    }

    static func takesLines(_ field: FieldIdentity) -> Bool {
        guard CFGetTypeID(field.element) == AXUIElementGetTypeID() else { return false }
        return value(of: unsafeDowncast(field.element, to: AXUIElement.self), kAXRoleAttribute) as? String == kAXTextAreaRole
    }

    static func insert(_ text: String, in field: FieldIdentity) -> Bool {
        guard CFGetTypeID(field.element) == AXUIElementGetTypeID() else { return false }
        let element = unsafeDowncast(field.element, to: AXUIElement.self)
        guard let caret = value(of: element, "AXSelectedTextMarkerRange") else { return false }
        let change: [String: Any] = ["AXTextOperationType": "TextOperationReplacePreserveCase", "AXTextOperationMarkerRanges": [caret],
                                     "AXTextOperationReplacementString": text, "AXTextOperationSmartReplace": false]
        var answer: CFTypeRef?
        let result = AXUIElementCopyParameterizedAttributeValue(element, "AXTextOperation" as CFString, change as CFDictionary, &answer)
        if result != .success { log.notice("a task's result: the email answered \(result.rawValue, privacy: .public)") }
        return mayHaveTaken(result)
    }

    static func mayHaveTaken(_ answer: AXError) -> Bool { answer == .success || answer == .cannotComplete }

    static func end(of field: FieldIdentity, told end: Int) -> Int {
        guard CFGetTypeID(field.element) == AXUIElementGetTypeID() else { return end }
        return content(of: unsafeDowncast(field.element, to: AXUIElement.self))?.end ?? end
    }

    static func moveCaret(in field: FieldIdentity, to offset: Int) {
        var place = CFRange(location: offset, length: 0)
        guard CFGetTypeID(field.element) == AXUIElementGetTypeID(), let caret = AXValueCreate(.cfRange, &place) else { return }
        AXUIElementSetAttributeValue(unsafeDowncast(field.element, to: AXUIElement.self), kAXSelectedTextRangeAttribute as CFString, caret)
    }
}
