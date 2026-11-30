import AllInOneIMECore
import AppKit
import ApplicationServices
import AllInOneIMEMac
import InputMethodKit

/// What Accessibility tells of the conversation a field is in (`SessionOutput.readConversation`, `AutoLanguage`): the
/// focused window's title, and, in Slack and Chromium browsers, the last messages near the field. Where this app may use
/// Accessibility already (`AXIsProcessTrusted`: never asked for here), never in or around a password field, never during
/// secure input, within `budget` seconds all told, each call a quarter of a second at most. Off the main thread: it
/// waits on the app. Nothing of it is kept or logged here (lengths only).
enum ConversationReader {
    /// The apps whose messages are read near the field: Slack, and the Chromium browsers' pages (Gmail, a web chat). Not
    /// WeChat (4.x tells Accessibility nothing), nor any other app: its window's title only.
    static let messageApps: Set<String> = ["com.tinyspeck.slackmacgap", "com.google.chrome", "com.microsoft.edgemac",
                                           "com.brave.browser", "company.thebrowser.browser"]
    /// The most read all told, and how many elements and characters of messages.
    static let budget: TimeInterval = 0.3
    static let elementLimit = 300
    static let messageCharacters = AutoLanguage.scanned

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
        if parts.contains(.messages), let app, messageApps.contains(app.lowercased()),
           let focused = PageContextReader.element(application, kAXFocusedUIElementAttribute),
           !isSecure(focused) {
            read.messages = messages(above: focused, deadline: deadline)
        }
        return read
    }

    /// The text of what comes before the field in its page, nearest first, as far as `messageCharacters`: from each
    /// element above it on the way up to the page (its web area: Slack's, a browser tab's), the siblings before the one
    /// on the way, last first, each read depth first from its end. A chat's message list comes before its composer; its
    /// last messages are the nearest. Nil where the field is in no page (a browser's address bar), or nothing was read.
    /// Nothing of a password field.
    static func messages(above field: AXUIElement, deadline: TimeInterval) -> String? {
        var texts: [String] = [], count = 0, visited = 0
        var current = field
        func full() -> Bool {
            count >= messageCharacters || visited >= elementLimit || ProcessInfo.processInfo.systemUptime >= deadline
        }
        func collect(_ element: AXUIElement, depth: Int) {
            guard !full(), depth < 12 else { return }
            visited += 1
            AXUIElementSetMessagingTimeout(element, 0.05)
            let role = PageContextReader.string(element, kAXRoleAttribute)
            if isSecure(element) { return }
            if role == kAXStaticTextRole as String, let text = PageContextReader.string(element, kAXValueAttribute) {
                texts.append(text)
                count += text.count
                return
            }
            for child in PageContextReader.children(element).reversed() {
                collect(child, depth: depth + 1)
                if full() { return }
            }
        }
        var inPage = false
        for _ in 0..<24 {
            guard !inPage, ProcessInfo.processInfo.systemUptime < deadline, let parent = PageContextReader.parent(current) else { break }
            let role = PageContextReader.string(parent, kAXRoleAttribute)
            if role == kAXWindowRole as String { break }
            inPage = role == "AXWebArea"
            let child = current
            current = parent
            guard !full() else { continue }
            let siblings = PageContextReader.children(parent)
            if let at = siblings.firstIndex(where: { CFEqual($0, child) }) {
                for sibling in siblings[..<at].reversed() {
                    collect(sibling, depth: 0)
                    if full() { break }
                }
            }
        }
        guard inPage, !texts.isEmpty else { return nil }
        return String(texts.reversed().joined(separator: "\n").suffix(messageCharacters))
    }

    private static func isSecure(_ element: AXUIElement) -> Bool {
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
