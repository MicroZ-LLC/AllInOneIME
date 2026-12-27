import AllInOneIMECore
import AppKit
import ApplicationServices
import AllInOneIMEMac
import InputMethodKit

enum ConversationReader {
    static let budget: TimeInterval = 0.3

    static func read(app: String?, parts: ConversationRead.Parts) -> ConversationRead {
        var read = ConversationRead()
        guard let app, !FrontContextReader.isOwn(app), AXIsProcessTrusted(), !SecureInput.isOn,
            let pid = FocusedField.process(of: app), !FocusedField.isOwn(pid)
        else { return read }
        let deadline = ProcessInfo.processInfo.systemUptime + budget
        PageContextReader.boundCalls()
        let application = AXUIElementCreateApplication(pid)
        if parts.contains(.title), let window = element(application, kAXFocusedWindowAttribute, by: deadline, perCall: 0.1) {
            read.title = string(window, kAXTitleAttribute, by: deadline, perCall: 0.1)
        }
        if parts.contains(.messages), let focused = element(application, kAXFocusedUIElementAttribute, by: deadline, perCall: 0.1) {
            guard !isSecure(focused, by: deadline) else { return read }
            var walk = ConversationWalk(tree: AXTree(deadline: deadline))
            walk.tellsSides = false
            walk.catalystList = CatalystChatList.list(in: app)
            read.messages = walk.messages(above: focused)
            read.name = walk.name
            read.titleIsSpecific = !walk.noConversation && (walk.inPage || read.name != nil)
            read.inToolbar = walk.noConversation
            if let refusal = walk.refusal { log.notice("auto language: no messages taken (\(refusal.rawValue, privacy: .public))") }
            if walk.cutShort { log.notice("auto language: a read not answered in time cut the messages' read short") }
        }
        return read
    }

    static func bound(_ element: AXUIElement, by deadline: TimeInterval, perCall: TimeInterval) -> Bool {
        let left = deadline - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return false }
        AXUIElementSetMessagingTimeout(element, Float(max(0.001, min(perCall, left))))
        return true
    }

    static func string(_ element: AXUIElement, _ name: String, by deadline: TimeInterval, perCall: TimeInterval = 0.05) -> String? {
        bound(element, by: deadline, perCall: perCall) ? PageContextReader.string(element, name) : nil
    }

    static func element(_ element: AXUIElement, _ name: String, by deadline: TimeInterval, perCall: TimeInterval = 0.05) -> AXUIElement? {
        bound(element, by: deadline, perCall: perCall) ? PageContextReader.element(element, name) : nil
    }

    static func children(_ element: AXUIElement, by deadline: TimeInterval) -> [AXUIElement] {
        bound(element, by: deadline, perCall: 0.05) ? PageContextReader.children(element) : []
    }

    static func selectsText(_ element: AXUIElement, by deadline: TimeInterval) -> Bool {
        guard bound(element, by: deadline, perCall: 0.05) else { return false }
        var range: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &range) == .success,
            let range
        else { return false }
        return CFGetTypeID(range) == AXValueGetTypeID()
    }

    static func isSecure(_ element: AXUIElement, by deadline: TimeInterval) -> Bool {
        guard bound(element, by: deadline, perCall: 0.05) else { return true }
        return PageContextReader.string(element, kAXSubroleAttribute) == kAXSecureTextFieldSubrole as String
    }
}

extension AllInOneIMEInputController {
    @MainActor
    func readConversation(focus: Int, parts: ConversationRead.Parts, in client: IMKTextInput?) {
        guard passwordField == nil, !services.secureInputActive() else { return }
        let target = client ?? clientOverride ?? self.client()
        let app = target?.bundleIdentifier()
        let before =
            parts.contains(.text)
            ? FieldTextReading.read(
                from: target, before: AutoLanguage.scanned, after: 0, purpose: "auto language",
                secureInputActive: services.secureInputActive, isTerminal: Self.isTerminal(app:))?.before
            : nil
        let box = WeakBox(self)
        DispatchQueue.global(qos: .userInitiated).async {
            var read = ConversationReader.read(app: app, parts: parts)
            read.before = before
            DispatchQueue.main.async { MainActor.assumeIsolated { box.value?.received(.conversation(read, focus: focus)) } }
        }
    }
}
