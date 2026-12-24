enum WeChatReplaceHarness {
    static let stubs = #"""
#include <stdint.h>
// No Accessibility (nothing is read of the Mac's own apps); secure input off (a login window elsewhere would keep the
// field from composing); no key ever posted; no key tap made.
// Accessibility is allowed only when the child sets AIO_WX_AX (a kept draft in WeChat comes back only with it).
extern char *getenv(const char *name);
unsigned char AXIsProcessTrusted(void) { return getenv("AIO_WX_AX") ? 1 : 0; }
unsigned char AXIsProcessTrustedWithOptions(const void *options) { return getenv("AIO_WX_AX") ? 1 : 0; }
unsigned char IsSecureEventInputEnabled(void) { return 0; }
void CGEventPost(uint32_t tap, void *event) {}
void CGEventPostToPid(int pid, void *event) {}
void CGEventPostToPSN(void *psn, void *event) {}
void *CGEventTapCreate(uint32_t tap, uint32_t place, uint32_t options, uint64_t mask, void *callback, void *info) { return 0; }
"""#

    static let swift = #"""

// MARK: - WeChatSelectionReplaceAcceptanceTests' child (in place of main.swift's dispatch)

signal(SIGTERM, SIG_DFL)
Platform.current.secrets = .inMemory()

/// The on-device model's stand-in: the selection improved, three versions, at once, in the `drafts` block an AI
/// command's answer has (0.7.8: `@improve` is an AI command, in the conversation).
struct ReplaceModel: AppleModelBackend {
    var availability: AppleModelAvailability { .available }
    var contextSize: Int { 4096 }
    var supportedLanguages: Set<String> { ["en", "zh"] }
    func respond(to request: AppleModelRequest) -> AsyncThrowingStream<AppleModelSnapshot, Error> {
        AsyncThrowingStream { continuation in
            let versions = ["Hello, world.", "Hello, world!", "Hello there, world."]
            let text = "```drafts\n" + versions.joined(separator: "\n---\n") + "\n```"
            continuation.yield(AppleModelSnapshot(text: text))
            continuation.finish()
        }
    }
}
Platform.current.onDeviceModel = ReplaceModel()

/// A text field at the IMK level, its marked text part of its text (as NSTextView holds it). WeChat 4.2's message box
/// (`honoursRanges` false), as seen on screen (PR #213's fix left `hello wroldHello, world.` there): it tells its
/// selection (none when empty) and the text in a range, and honours a replacement range, `insertText`'s and
/// `setMarkedText`'s alike, only where it is what the field has selected now; any other range is ignored, and the text
/// goes in place of the marked text, else of what is selected (at the caret, with nothing selected). Shift+← moves the
/// selection's start back a character (a grapheme cluster), its end staying (`selectCharactersBefore`). TextEdit's
/// NSTextView honours every range. Every mark and insert is kept in `calls`, with what was selected then.
final class ReplaceField: NSObject, IMKTextInput {
    let app: String
    let honoursRanges: Bool
    var text = ""
    var selection = NSRange(location: 0, length: 0)
    var marked: NSRange?
    private(set) var calls: [String] = []

    init(app: String, honoursRanges: Bool) {
        self.app = app
        self.honoursRanges = honoursRanges
        super.init()
    }

    var markedText: String { marked.map { (text as NSString).substring(with: $0) } ?? "" }

    static func shown(_ range: NSRange) -> String {
        range.location == NSNotFound ? "{NotFound}" : "{\(range.location), \(range.length)}"
    }
    static func plain(_ value: Any?) -> String { (value as? NSAttributedString)?.string ?? value as? String ?? "" }

    private func fits(_ range: NSRange) -> Bool {
        range.location != NSNotFound && range.length != NSNotFound && NSMaxRange(range) <= (text as NSString).length
    }

    /// Where text given for `range` goes: there where the field honours it (WeChat: only what is selected now), else in
    /// place of the marked text, else of the selection.
    private func place(for range: NSRange) -> NSRange {
        fits(range) && (honoursRanges || range == selection) ? range : marked ?? selection
    }

    private func record(_ what: String, _ string: String, _ range: NSRange) {
        calls.append("\(what) \(string)@\(Self.shown(range)) [selected \(Self.shown(selection))]")
    }

    func insertText(_ string: Any!, replacementRange: NSRange) {
        takeKeysDue()
        let s = Self.plain(string)
        record("insert", s, replacementRange)
        let range = place(for: replacementRange)
        text = (text as NSString).replacingCharacters(in: range, with: s)
        marked = nil
        selection = NSRange(location: range.location + (s as NSString).length, length: 0)
    }

    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        takeKeysDue()
        let s = Self.plain(string)
        record("mark", s, replacementRange)
        let range = place(for: replacementRange)
        text = (text as NSString).replacingCharacters(in: range, with: s)
        let length = (s as NSString).length
        marked = length == 0 ? nil : NSRange(location: range.location, length: length)
        selection = NSRange(location: range.location + min(max(selectionRange.location, 0), length), length: 0)
    }

    private(set) var keysDue: [Date] = []

    func keysPosted(_ count: Int, startingIn start: TimeInterval) {
        let posted = Date()
        keysDue += (0..<count).map { posted.addingTimeInterval(start + Double($0) * 0.005) }
    }

    private func takeKeysDue() {
        let now = Date()
        let arrived = keysDue.prefix { $0 <= now }.count
        guard arrived > 0 else { return }
        keysDue.removeFirst(arrived)
        selectCharactersBefore(arrived)
    }

    /// Shift+← `count` times: the selection's start back that many characters (grapheme clusters, as the field moves
    /// by them), its end where it was.
    func selectCharactersBefore(_ count: Int) {
        let end = NSMaxRange(selection)
        let before = (text as NSString).substring(to: selection.location)
        let start = before.dropLast(max(count, 0)).utf16.count
        selection = NSRange(location: start, length: end - start)
    }

    func selectedRange() -> NSRange {
        takeKeysDue()
        if !honoursRanges, text.isEmpty { return NSRange(location: NSNotFound, length: NSNotFound) }
        return selection
    }
    func markedRange() -> NSRange { marked ?? NSRange(location: NSNotFound, length: 0) }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        fits(range) ? NSAttributedString(string: (text as NSString).substring(with: range)) : nil
    }
    func length() -> Int { honoursRanges ? (text as NSString).length : 0 }
    func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
                        inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { NSNotFound }
    func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
        lineRect?.pointee = NSRect(x: 420, y: 560, width: 1, height: 18)
        return [:]
    }
    func validAttributesForMarkedText() -> [Any]! { [] }
    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
    func selectMode(_ modeIdentifier: String!) {}
    func supportsUnicode() -> Bool { true }
    func bundleIdentifier() -> String! { app }
    func windowLevel() -> CGWindowLevel { CGWindowLevelForKey(.normalWindow) }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
    func uniqueClientIdentifierString() -> String! { "wechat-replace-\(app)" }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
        NSRect(x: 420, y: 560, width: 1, height: 18)
    }
}

/// Lets the child compile against a controller without `selectBackwards` (the change this suite asks for): the
/// controller's own property wins where it has one; this one keeps nothing (what is set is never called) and says so.
@MainActor protocol SelectBackwardsMissing: AnyObject {}
extension SelectBackwardsMissing {
    var selectBackwards: (Int) -> Void {
        get { { _ in } }
        set { WeChatReplace.say("selectBackwardsProperty", "missing") }
    }
}
extension AllInOneIMEInputController: SelectBackwardsMissing {}

@MainActor
enum WeChatReplace {
    static let weChat = "com.tencent.xinWeChat", textEdit = "com.apple.TextEdit"
    static let selected = "hello wrold", result = "Hello, world."
    static var controller: AllInOneIMEInputController!
    static var field: ReplaceField!
    /// What the controller asked of `selectBackwards`, and whether the field follows the Shift+← keys it stands for
    /// (`false`: a field that never moves its selection).
    static var backwards: [Int] = []
    static var fieldFollowsKeys = true

    static var passwordReads = 0
    static var outlasted = false

    static func outlast(_ seconds: TimeInterval) {
        outlasted = false
        Task { @MainActor in
            let end = Date().addingTimeInterval(seconds)
            while Date() < end { try? await Task.sleep(nanoseconds: 20_000_000) }
            outlasted = true
        }
        guard pump(seconds + 40, until: { outlasted }) else {
            say("FAIL", "the run loop didn't turn for \(seconds) s of waiting")
            exit(3)
        }
        pump(0.4)
    }

    static func say(_ key: String, _ value: Any) {
        print("KV\t\(key)\t" + Data("\(value)".utf8).base64EncodedString())
        fflush(stdout)
    }

    @discardableResult
    static func pump(_ seconds: TimeInterval, until done: () -> Bool = { false }) -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while Date() < deadline {
            if done() { return true }
            RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.005))
        }
        return done()
    }

    /// A key down as AppKit hands it over; one the input method leaves the app is typed by it (a printable one).
    static func press(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                     windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                     isARepeat: false, keyCode: code)!
        if !controller.handle(event, client: field), characters.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value < 0xF700 }) {
            field.insertText(characters, replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        pump(0.05)
    }

    static func trigger() { press("~", 0x32, .shift) }
    static func type(_ letters: String) { for ch in letters { press(String(ch), SelfTest.keyCodes[ch] ?? 0) } }

    /// A controller of English only, the command trigger "~", the on-device model's stand-in; nothing of the user's.
    /// The field holds `text` with `selection` selected.
    static func make(app: String, text: String = selected, selection: NSRange? = nil) {
        NSApplication.shared.setActivationPolicy(.accessory)
        KeyGuard.shared.disabled = true
        ClipboardHistoryShared.isolated = true
        AllInOneIMEInputController.microphoneAllowed = false
        CandidatePanel.shared.alphaValue = 0
        CandidatePanel.shared.ignoresMouseEvents = true
        LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
        // WeChat's Accessibility tells no field: whether it is a password field is unknown there; TextEdit's isn't one.
        AllInOneIMEInputController.focusedFieldReaders.isSecure = { app in
            defer { DispatchQueue.main.async { MainActor.assumeIsolated { WeChatReplace.passwordReads += 1 } } }
            return app == WeChatReplace.weChat ? nil : false
        }
        // A kept draft's field, as the Mac tells it: no focused element (WeChat), the input source this one's.
        let keeper = DraftKeeper.shared
        keeper.readers.identity = { nil }
        keeper.readers.sourceIsOurs = { true }
        keeper.readers.distributed = NotificationCenter()
        keeper.settle = 0.01
        guard let made = AllInOneIMEInputController(server: nil, delegate: nil, client: nil) else {
            say("FAIL", "no input controller")
            exit(3)
        }
        controller = made
        var config = Config.default
        config.uiLanguage = "en"
        config.checkForUpdates = false
        config.autocomplete = false
        config.provider = .apple
        config.commandTrigger = "~"
        config.setOrder([Language.english])
        config.setOrder([OutputLanguage.english])
        let settings = config
        controller.services.loadSettings = { settings }
        controller.services.converter = Converter(loadConfig: { settings }, appleModel: ReplaceModel())
        controller.services.learned = LearnedShared.store
        controller.services.secureInputActive = { false }
        controller.services.pointerUsedWithin = { _ in false }
        controller.services.buttonUsedWithin = { _ in false }
        (controller.services.loadCommandUsage, controller.services.saveCommandUsage) = ({ CommandUsage() }, { _ in })
        (controller.services.loadExtensions, controller.services.plugins) = ({ _, _ in .empty }, { _ in [] })
        controller.services.takeRenameNotice = { _ in nil }
        controller.selectionByAccessibility = false
        controller.warmsUpVision = false
        controller.recordApp = { _ in }
        (controller.canPasteInTerminal, controller.pasteInTerminal) = ({ false }, { _ in true })
        (controller.passPasteKey, controller.passCommandV, controller.setCapsLock) = ({}, {}, { _ in })
        // WeChat is told as a Chromium app (#193, #197: its frameworks), whatever this Mac has installed.
        controller.chromiumApp = { $0 == WeChatReplace.weChat }
        // Shift+← `count` times, as posted to the system: WeChat moves its selection as each key comes, a little later.
        controller.selectBackwards = { count in
            WeChatReplace.backwards.append(count)
            guard WeChatReplace.fieldFollowsKeys else { return }
            WeChatReplace.field.keysPosted(count, startingIn: 0.02)
        }
        controller.applySettings()
        field = ReplaceField(app: app, honoursRanges: app != weChat)
        field.text = text
        field.selection = selection ?? NSRange(location: 0, length: (text as NSString).length)
        controller.clientOverride = field
        controller.apply(controller.session.handle(.focus(FieldInfo(app: app))).outputs, client: field)
        pump(0.3)
        say("passwordFieldAnswered", pump(10) { passwordFieldAnswered(in: app) })
        controller.composer.setInputMode(.english)
    }

    static func passwordFieldAnswered(in app: String) -> Bool {
        let trigger = KeyEvent(keyCode: 0x32, characters: "~", modifiers: .shift)
        let context = FieldContext(read: [.secure, .beforeCaret], field: FieldInfo(app: app), beforeCaret: .nothing)
        let wants = controller.session.fieldWants(for: trigger, given: context)
        return wants.contains(.beforeCaret) && !wants.contains(.passwordField)
    }

    /// The trigger on the selection and `improve`, as typed on screen.
    static func command() {
        let before = field.calls.count
        trigger()
        say("triggerCalls", field.calls[before...].joined(separator: " | "))
        say("afterTrigger", "\(field.text)|\(ReplaceField.shown(field.selection))")
        say("selectionRead", controller.composer.selection?.text ?? "")
        type("improve")
    }

    /// ⏎ ⏎ (the command, then run on the selection), the stand-in's versions in the conversation (0.7.8), ⇧⏎: version 1,
    /// the one reading `result`, inserted; `before` changes the field first. What the field got for it (until the result
    /// is in and nothing marked, or 30 s: the controller may wait for the field's selection), and what it holds then.
    static func pick(putsIn: Bool = true, before change: (() -> Void)? = nil) {
        press("\r", VirtualKey.returnKey)
        if !controller.composer.isLevelTwo { press("\r", VirtualKey.returnKey) }
        say("choosing", pump(30) { controller.composer.phase == .choosing })
        say("rows", controller.composer.choices.map(\.text).joined(separator: " | "))
        say("picked", controller.composer.choices.first { $0.kind == .version }?.text ?? "")
        change?()
        let before = field.calls.count
        press("\r", VirtualKey.returnKey, .shift)
        if putsIn {
            pump(30) { field.marked == nil && field.calls[before...].contains { $0.hasPrefix("insert \(result)@") } }
        } else {
            outlast(1.5)
        }
        pump(0.1)
        say("pickCalls", field.calls[before...].joined(separator: " | "))
        say("selectBackwards", backwards.map(String.init).joined(separator: ","))
        say("document", field.text)
        say("marked", field.markedText)
    }

    /// The focus lost and back in the same field (a notification took it) while `~improve` is written on the selection:
    /// the draft kept and shown again (`leaveFocus`, `takeFocus`; WeChat's field told as no element), in a new field
    /// session.
    static func leaveAndComeBack() {
        // What `draftStarted` asks on screen, which the self-test's fields (`clientOverride`) never are.
        DraftKeeper.shared.typedIn(by: controller)
        pump(0.2)
        pump(10) { DraftKeeper.shared.elementTypedIn(by: controller) != nil }
        let session = controller.fieldSession
        controller.deactivateServer(field)
        say("keptOnLeave", controller.session.keepsDraft)
        let readsBefore = passwordReads
        controller.activateServer(field)
        say("answeredOnReturn", pump(10) { !controller.session.keepsDraft && passwordReads > readsBefore })
        pump(0.3)
        say("restored", !controller.session.keepsDraft && controller.composer.isComposing && controller.composer.draftInPanel)
        say("newFieldSession", controller.fieldSession != session)
        say("afterReturn", "\(field.text)|\(ReplaceField.shown(field.selection))")
    }

    static func main() {
        let way = arguments.first ?? ""
        switch way {
        case "wechat":
            make(app: weChat)
            command()
            pick()
            // The field read back as a replace not taken is (`replacementChecks`: 0.3 and 1 s).
            outlast(1.6)
            say("selectionOff", LearnedShared.store.selectionOff(in: weChat))
            (field.text, field.selection, field.marked) = ("see you tomorow", NSRange(location: 0, length: 15), nil)
            trigger()
            say("againRead", controller.composer.selection?.text ?? "")
            say("againInPanel", controller.composer.draftInPanel)
        case "wechat-kept":
            setenv("AIO_WX_AX", "1", 1)
            make(app: weChat)
            command()
            leaveAndComeBack()
            pick()
        case "wechat-multibyte":
            // "你好 😀" after "Hi ": 4 characters, 5 UTF-16 units.
            make(app: weChat, text: "Hi 你好 😀", selection: NSRange(location: 3, length: 5))
            command()
            pick()
        case "wechat-changed":
            make(app: weChat)
            command()
            // The field no longer holds the selection's text at its range (the caret still after it).
            pick { (field.text, field.selection, field.marked) = ("HELLO WROLD", NSRange(location: 11, length: 0), nil) }
        case "wechat-caret-moved":
            make(app: weChat)
            command()
            // The text still there, the caret no longer right after it.
            pick(putsIn: false) { field.selection = NSRange(location: 5, length: 0) }
        case "wechat-unmoved":
            make(app: weChat)
            fieldFollowsKeys = false
            command()
            pick()
        case "textedit":
            make(app: textEdit)
            command()
            pick()
        case "wechat-esc":
            make(app: weChat)
            command()
            press("\r", VirtualKey.returnKey)
            for _ in 0..<4 where controller.composer.isComposing { press("\u{1B}", VirtualKey.escape) }
            pump(0.6)
            say("composing", controller.composer.isComposing)
            say("document", field.text)
            say("marked", field.markedText)
            say("calls", field.calls.joined(separator: " | "))
            say("selectBackwards", backwards.map(String.init).joined(separator: ","))
        default:
            say("FAIL", "unknown way \(way)")
            exit(2)
        }
        exit(0)
    }
}

MainActor.assumeIsolated { WeChatReplace.main() }
exit(0)
"""#
}
