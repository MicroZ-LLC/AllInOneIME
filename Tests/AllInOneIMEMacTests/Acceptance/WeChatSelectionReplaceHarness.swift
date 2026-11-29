// The child of WeChatSelectionReplaceAcceptanceTests: what follows main.swift's `let arguments = …` (the input
// controller, a field of the child's own, the keys pressed as on screen), and C stand-ins, linked in ahead of the
// system's, that keep it from Accessibility, secure input, posting keys and making a key tap.
enum WeChatReplaceHarness {
    static let stubs = #"""
#include <stdint.h>
// No Accessibility (nothing is read of the Mac's own apps); secure input off (a login window elsewhere would keep the
// field from composing); no key ever posted; no key tap made.
unsigned char AXIsProcessTrusted(void) { return 0; }
unsigned char AXIsProcessTrustedWithOptions(const void *options) { return 0; }
unsigned char IsSecureEventInputEnabled(void) { return 0; }
void CGEventPost(uint32_t tap, void *event) {}
void *CGEventTapCreate(uint32_t tap, uint32_t place, uint32_t options, uint64_t mask, void *callback, void *info) { return 0; }
"""#

    static let swift = #"""

// MARK: - WeChatSelectionReplaceAcceptanceTests' child (in place of main.swift's dispatch)

signal(SIGTERM, SIG_DFL)
Platform.current.secrets = .inMemory()

/// The on-device model's stand-in: "hello wrold" improved, three versions, at once.
struct ReplaceModel: AppleModelBackend {
    var availability: AppleModelAvailability { .available }
    var contextSize: Int { 4096 }
    var supportedLanguages: Set<String> { ["en", "zh"] }
    func respond(to request: AppleModelRequest) -> AsyncThrowingStream<AppleModelSnapshot, Error> {
        AsyncThrowingStream { continuation in
            continuation.yield(AppleModelSnapshot(text: "EN: Hello, world.\nEN: Hello, world!\nEN: Hello there, world."))
            continuation.finish()
        }
    }
}
Platform.current.onDeviceModel = ReplaceModel()

/// A text field at the IMK level, its marked text part of its text (as NSTextView holds it). WeChat 4.2's message box
/// (`honoursInsertRange` false), as seen on screen: it tells its selection (none when empty) and the text in a range,
/// honours `setMarkedText`'s replacement range, and ignores `insertText`'s: the text goes in place of the marked text,
/// else of what is selected (at the caret). TextEdit's NSTextView honours both. Every mark and insert is kept in `calls`.
final class ReplaceField: NSObject, IMKTextInput {
    let app: String
    let honoursInsertRange: Bool
    var text = ""
    var selection = NSRange(location: 0, length: 0)
    var marked: NSRange?
    private(set) var calls: [String] = []

    init(app: String, honoursInsertRange: Bool) {
        self.app = app
        self.honoursInsertRange = honoursInsertRange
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

    func insertText(_ string: Any!, replacementRange: NSRange) {
        let s = Self.plain(string)
        calls.append("insert \(s)@\(Self.shown(replacementRange))")
        let range = honoursInsertRange && fits(replacementRange) ? replacementRange : marked ?? selection
        text = (text as NSString).replacingCharacters(in: range, with: s)
        marked = nil
        selection = NSRange(location: range.location + (s as NSString).length, length: 0)
    }

    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {
        let s = Self.plain(string)
        calls.append("mark \(s)@\(Self.shown(replacementRange))")
        let range = fits(replacementRange) ? replacementRange : marked ?? selection
        text = (text as NSString).replacingCharacters(in: range, with: s)
        let length = (s as NSString).length
        marked = length == 0 ? nil : NSRange(location: range.location, length: length)
        selection = NSRange(location: range.location + min(max(selectionRange.location, 0), length), length: 0)
    }

    func selectedRange() -> NSRange {
        if !honoursInsertRange, text.isEmpty { return NSRange(location: NSNotFound, length: NSNotFound) }
        return selection
    }
    func markedRange() -> NSRange { marked ?? NSRange(location: NSNotFound, length: 0) }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        fits(range) ? NSAttributedString(string: (text as NSString).substring(with: range)) : nil
    }
    func length() -> Int { honoursInsertRange ? (text as NSString).length : 0 }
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

@MainActor
enum WeChatReplace {
    static let weChat = "com.tencent.xinWeChat", textEdit = "com.apple.TextEdit"
    static let selected = "hello wrold", result = "Hello, world."
    static var controller: AllInOneIMEInputController!
    static var field: ReplaceField!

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
    static func make(app: String) {
        NSApplication.shared.setActivationPolicy(.accessory)
        KeyGuard.shared.disabled = true
        ClipboardHistoryShared.isolated = true
        AllInOneIMEInputController.microphoneAllowed = false
        CandidatePanel.shared.alphaValue = 0
        CandidatePanel.shared.ignoresMouseEvents = true
        LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
        // WeChat's Accessibility tells no field: whether it is a password field is unknown there; TextEdit's isn't one.
        AllInOneIMEInputController.focusedFieldReaders.isSecure = { $0 == WeChatReplace.weChat ? nil : false }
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
        controller.applySettings()
        field = ReplaceField(app: app, honoursInsertRange: app != weChat)
        field.text = selected
        field.selection = NSRange(location: 0, length: (selected as NSString).length)
        controller.clientOverride = field
        controller.apply(controller.session.handle(.focus(FieldInfo(app: app))).outputs, client: field)
        pump(0.3)
        controller.composer.setInputMode(.english)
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

    /// ⏎ ⏎ (the command, then run on the selection), the stand-in's versions, the one reading `result` highlighted, ⏎.
    static func pick(changingTheField: Bool) {
        press("\r", VirtualKey.returnKey)
        if !controller.composer.isLevelTwo { press("\r", VirtualKey.returnKey) }
        say("choosing", pump(5) { controller.composer.phase == .choosing })
        say("rows", controller.composer.choices.map(\.text).joined(separator: " | "))
        for _ in 0..<6 {
            let choices = controller.composer.choices, at = controller.composer.highlighted
            guard choices.indices.contains(at), choices[at].text != result else { break }
            press("", VirtualKey.down)
        }
        let choices = controller.composer.choices, at = controller.composer.highlighted
        say("picked", choices.indices.contains(at) ? choices[at].text : "")
        if changingTheField {
            // The field no longer holds the selection's text at its range (the caret still after it).
            (field.text, field.selection, field.marked) = ("HELLO WROLD", NSRange(location: 11, length: 0), nil)
        }
        let before = field.calls.count
        press("\r", VirtualKey.returnKey)
        pump(0.3)
        say("pickCalls", field.calls[before...].joined(separator: " | "))
        say("document", field.text)
        say("marked", field.markedText)
    }

    static func main() {
        let way = arguments.first ?? ""
        make(app: way == "textedit" ? textEdit : weChat)
        switch way {
        case "wechat":
            command()
            pick(changingTheField: false)
            // The field read back as a replace not taken is (`replacementChecks`: 0.3 and 1 s).
            pump(1.6)
            say("selectionOff", LearnedShared.store.selectionOff(in: weChat))
            (field.text, field.selection, field.marked) = ("see you tomorow", NSRange(location: 0, length: 15), nil)
            trigger()
            say("againRead", controller.composer.selection?.text ?? "")
            say("againInPanel", controller.composer.draftInPanel)
        case "wechat-changed":
            command()
            pick(changingTheField: true)
        case "textedit":
            command()
            pick(changingTheField: false)
        case "wechat-esc":
            command()
            press("\r", VirtualKey.returnKey)
            for _ in 0..<4 where controller.composer.isComposing { press("\u{1B}", VirtualKey.escape) }
            pump(0.3)
            say("composing", controller.composer.isComposing)
            say("document", field.text)
            say("marked", field.markedText)
            say("calls", field.calls.joined(separator: " | "))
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
