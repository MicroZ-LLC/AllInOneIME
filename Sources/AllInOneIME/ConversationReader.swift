import AllInOneIMECore
import AppKit
import ApplicationServices
import AllInOneIMEMac
import InputMethodKit

/// What Accessibility tells of the conversation a field is in (`SessionOutput.readConversation`, `AutoLanguage`): the
/// focused window's title, and, in any app that shows them to Accessibility, the last messages above the field and the
/// conversation's name (`ConversationWalk`). Where this app may use Accessibility already (`AXIsProcessTrusted`: never
/// asked for here), never in or around a password field, never during secure input, within `budget` seconds all told,
/// each call a quarter of a second at most. Off the main thread: it waits on the app. Nothing of it is kept or logged
/// here (lengths only).
enum ConversationReader {
    /// The most read all told, and how many elements (`nameElements` of them for the conversation's name at most) and
    /// characters of messages.
    static let budget: TimeInterval = 0.3
    static let elementLimit = 300
    static let nameElements = 60
    static let messageCharacters = AutoLanguage.scanned

    /// The only thing known of particular apps here (the owner's OK, 0.7.6): the identifiers of the element that shows
    /// the conversation's name where the window's title is the app's own. Messages' title over the transcript,
    /// WhatsApp's chat header.
    static let nameIdentifiers: Set<String> = ["ConversationTitle", "NavigationBar_HeaderViewButton"]

    /// `parts` of the conversation `app` (its bundle id: the app being typed in) is in, but the text before the caret
    /// (the input controller reads that through the field itself). Any thread but the main one.
    static func read(app: String?, parts: ConversationRead.Parts) -> ConversationRead {
        var read = ConversationRead()
        guard AXIsProcessTrusted(), !SecureInput.isOn, let pid = FocusedField.process(of: app) else { return read }
        let deadline = ProcessInfo.processInfo.systemUptime + budget
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.25)
        if parts.contains(.title), let window = PageContextReader.element(application, kAXFocusedWindowAttribute) {
            AXUIElementSetMessagingTimeout(window, 0.25)
            read.title = PageContextReader.string(window, kAXTitleAttribute)
        }
        // The name with the messages only: the key it goes into is the same in every read of this field.
        if parts.contains(.messages), let focused = PageContextReader.element(application, kAXFocusedUIElementAttribute),
           !isSecure(focused) {
            var walk = ConversationWalk(deadline: deadline)
            read.messages = walk.messages(above: focused)
            read.name = walk.name
        }
        return read
    }

    static func isSecure(_ element: AXUIElement) -> Bool {
        PageContextReader.string(element, kAXSubroleAttribute) == kAXSecureTextFieldSubrole as String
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
