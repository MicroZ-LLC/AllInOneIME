import AllInOneIMECore
import AppKit
import ApplicationServices
import AllInOneIMEMac
import InputMethodKit

/// What Accessibility tells of the conversation a field is in (`SessionOutput.readConversation`, `AutoLanguage`): the
/// focused window's title, and, in any app that shows them to Accessibility, the last messages above the field and the
/// conversation's name (`ConversationWalk`): only where the focused element is a field text is typed in and no search
/// field, toolbar's field or item of a list, and what was read looks like a conversation's (`ConversationShape`). Never
/// in the input method's own apps (`FrontContextReader.isOwn`). Where this app may use Accessibility already
/// (`AXIsProcessTrusted`: never asked for here), never in or around a password field, never during secure input, within `budget` seconds all told: each call bounded by what is left of it just
/// before it is made (`string`, `element`, `children`, `selectsText` here), none made once it is spent. Off the main
/// thread: it waits on the app. Nothing of it is kept or logged here (the rule that refused it at most).
enum ConversationReader {
    /// The most read all told (the walk's own limits: `conversationElements`, `conversationCharacters`).
    static let budget: TimeInterval = 0.3

    /// `parts` of the conversation `app` (its bundle id: the app being typed in) is in, but the text before the caret
    /// (the input controller reads that through the field itself). Any thread but the main one.
    static func read(app: String?, parts: ConversationRead.Parts) -> ConversationRead {
        var read = ConversationRead()
        // Never the input method's own windows (its AI conversation, Settings): Accessibility asked of this process
        // runs here, off the main thread, inside SwiftUI's view graph, and the main thread then waits on its lock.
        guard let app, !FrontContextReader.isOwn(app), AXIsProcessTrusted(), !SecureInput.isOn,
              let pid = FocusedField.process(of: app), !FocusedField.isOwn(pid) else { return read }
        let deadline = ProcessInfo.processInfo.systemUptime + budget
        PageContextReader.boundCalls()  // an element not bounded here waits a quarter of a second at most
        let application = AXUIElementCreateApplication(pid)
        if parts.contains(.title), let window = element(application, kAXFocusedWindowAttribute, by: deadline, perCall: 0.1) {
            read.title = string(window, kAXTitleAttribute, by: deadline, perCall: 0.1)
        }
        // The name with the messages only: the key it goes into is the same in every read of this field. Whether the
        // title tells the conversation (a page's, or with the name) and whether the field is a toolbar's, by the walk.
        if parts.contains(.messages), let focused = element(application, kAXFocusedUIElementAttribute, by: deadline, perCall: 0.1) {
            guard !isSecure(focused, by: deadline) else { return read }
            var walk = ConversationWalk(tree: AXTree(deadline: deadline))
            walk.tellsSides = false  // the language the messages are in, never who wrote them
            read.messages = walk.messages(above: focused)
            read.name = walk.name
            // A search field, an item of a list, no field: as a toolbar's field to the session, nothing kept for it.
            read.titleIsSpecific = !walk.noConversation && (walk.inPage || read.name != nil)
            read.inToolbar = walk.noConversation
            // Which rule, never what was read: how the rules are checked in real apps.
            if let refusal = walk.refusal { log.notice("auto language: no messages taken (\(refusal.rawValue, privacy: .public))") }
            if walk.cutShort { log.notice("auto language: a read not answered in time cut the messages' read short") }
        }
        return read
    }

    /// `element`'s next call waits no longer than what is left before `deadline`, `perCall` at most. Set again before
    /// each call: an element keeps its timeout, and one asked several times would wait its first one each time. False
    /// once nothing is left: no call is made then.
    private static func bound(_ element: AXUIElement, by deadline: TimeInterval, perCall: TimeInterval) -> Bool {
        let left = deadline - ProcessInfo.processInfo.systemUptime
        guard left > 0 else { return false }
        AXUIElementSetMessagingTimeout(element, Float(max(0.001, min(perCall, left))))
        return true
    }

    /// `PageContextReader.string`, `element` and `children`, each bounded by `deadline` as it is made (`bound`).
    static func string(_ element: AXUIElement, _ name: String, by deadline: TimeInterval, perCall: TimeInterval = 0.05) -> String? {
        bound(element, by: deadline, perCall: perCall) ? PageContextReader.string(element, name) : nil
    }

    static func element(_ element: AXUIElement, _ name: String, by deadline: TimeInterval, perCall: TimeInterval = 0.05) -> AXUIElement? {
        bound(element, by: deadline, perCall: perCall) ? PageContextReader.element(element, name) : nil
    }

    static func children(_ element: AXUIElement, by deadline: TimeInterval) -> [AXUIElement] {
        bound(element, by: deadline, perCall: 0.05) ? PageContextReader.children(element) : []
    }

    /// Whether `element` tells a selected text range (a field text is typed in, whatever its role: a page's
    /// content-editable); not where it couldn't be asked in time.
    static func selectsText(_ element: AXUIElement, by deadline: TimeInterval) -> Bool {
        guard bound(element, by: deadline, perCall: 0.05) else { return false }
        var range: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &range) == .success,
              let range else { return false }
        return CFGetTypeID(range) == AXValueGetTypeID()
    }

    /// Whether `element` is a password field; one whose subrole couldn't be asked in time counts as one: nothing of it.
    static func isSecure(_ element: AXUIElement, by deadline: TimeInterval) -> Bool {
        guard bound(element, by: deadline, perCall: 0.05) else { return true }
        return PageContextReader.string(element, kAXSubroleAttribute) == kAXSecureTextFieldSubrole as String
    }
}

extension AllInOneIMEInputController {
    /// `SessionOutput.readConversation`: the text before the caret through the field itself (`FieldTextReading.read`, on the
    /// main thread, as autocomplete's read after a pause), the rest through Accessibility off it (`ConversationReader`),
    /// then handed back for the focus it was asked in (`SessionEvent.conversation`). Nothing during secure input. The
    /// self-test's harness field answers nothing (its focused element is never the harness's).
    @MainActor
    func readConversation(focus: Int, parts: ConversationRead.Parts, in client: IMKTextInput?) {
        guard passwordField == nil, !services.secureInputActive() else { return }
        let target = client ?? clientOverride ?? self.client()
        let app = target?.bundleIdentifier()
        let before = parts.contains(.text)
            ? FieldTextReading.read(from: target, before: AutoLanguage.scanned, after: 0, purpose: "auto language",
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
