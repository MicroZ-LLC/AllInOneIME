enum WeChatReselectHarness {
    static let stubs = #"""
#include <stdint.h>
unsigned char AXIsProcessTrusted(void) { return 0; }
unsigned char AXIsProcessTrustedWithOptions(const void *options) { return 0; }
unsigned char IsSecureEventInputEnabled(void) { return 0; }
void CGEventPost(uint32_t tap, void *event) {}
void CGEventPostToPid(int pid, void *event) {}
void CGEventPostToPSN(void *psn, void *event) {}
void *CGEventTapCreate(uint32_t tap, uint32_t place, uint32_t options, uint64_t mask, void *callback, void *info) { return 0; }
"""#

    static let swift = #"""

signal(SIGTERM, SIG_DFL)
Platform.current.secrets = .inMemory()

struct ReselectModel: AppleModelBackend {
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
Platform.current.onDeviceModel = ReselectModel()

final class ReselectField: NSObject, IMKTextInput {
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

    private func place(for range: NSRange) -> NSRange {
        fits(range) && (honoursRanges || range == selection) ? range : marked ?? selection
    }

    private(set) var texts: [String] = []

    private func record(_ what: String, _ string: String, _ range: NSRange) {
        calls.append("\(what) \(string)@\(Self.shown(range)) [selected \(Self.shown(selection))]")
        texts.append(string)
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
    func uniqueClientIdentifierString() -> String! { "wechat-reselect-\(app)" }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
        NSRect(x: 420, y: 560, width: 1, height: 18)
    }
}

@MainActor
enum Reselect {
    static let weChat = "com.tencent.xinWeChat", slack = "com.tinyspeck.slackmacgap", textEdit = "com.apple.TextEdit"
    static let selected = "hello wrold", wrapped = "**hello wrold**", clipboard = "Hello, world.", signature = "Best wishes"
    static var controller: AllInOneIMEInputController!
    static var field: ReselectField!
    static var backwards: [Int] = []
    static var fieldFollowsKeys = true
    static var returns: [String] = []
    static var duringKey = Set<Int>()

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

    static func press(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = []) {
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                     windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                     isARepeat: false, keyCode: code)!
        let before = field.calls.count
        let handled = controller.handle(event, client: field)
        duringKey.formUnion(before..<field.calls.count)
        if code == VirtualKey.returnKey {
            let during = field.calls.indices.dropFirst(before)
            let marked = during.contains { field.calls[$0].hasPrefix("mark ") && !field.texts[$0].isEmpty }
            let inserted = during.contains { field.calls[$0].hasPrefix("insert ") && field.texts[$0].utf16.count >= 2 }
            returns.append("\(handled ? "taken" : "passed") \(marked ? "marked" : inserted ? "inserted" : "nothing")")
        }
        if !handled, characters.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value < 0xF700 }) {
            field.insertText(characters, replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        pump(0.05)
    }

    static func trigger() { press("~", 0x32, .shift) }
    static func type(_ letters: String) { for ch in letters { press(String(ch), SelfTest.keyCodes[ch] ?? 0) } }

    static func make(app: String, text: String = selected, selection: NSRange? = nil, typeOut: Bool = false,
                     accessibility: Bool = true) {
        NSApplication.shared.setActivationPolicy(.accessory)
        KeyGuard.shared.disabled = true
        ClipboardHistoryShared.isolated = true
        AllInOneIMEInputController.microphoneAllowed = false
        CandidatePanel.shared.alphaValue = 0
        CandidatePanel.shared.ignoresMouseEvents = true
        LearnedShared.store = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
        AllInOneIMEInputController.focusedFieldReaders.isSecure = { $0 == Reselect.weChat ? nil : false }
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
        config.customCommands = [
            CustomCommand(name: "bold", type: .snippet, text: "**{selection}**"),
            CustomCommand(name: "cbquote", type: .snippet, text: "{clipboard}"),
            CustomCommand(name: "mysig", type: .snippet, text: Reselect.signature),
        ]
        config.typeOut = typeOut
        config.typeOutVaries = false
        config.typeOutMistakes = false
        let settings = config
        controller.services.loadSettings = { settings }
        controller.services.converter = Converter(loadConfig: { settings }, appleModel: ReselectModel())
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
        controller.readClipboard = { .text(Reselect.clipboard) }
        controller.typeOutSleep = { _ in try? await Task.sleep(nanoseconds: 2_000_000) }
        controller.chromiumApp = { $0 == Reselect.weChat || $0 == Reselect.slack }
        controller.electronApp = { $0 == Reselect.slack }
        fieldFollowsKeys = accessibility
        controller.selectBackwards = { count in
            Reselect.backwards.append(count)
            guard Reselect.fieldFollowsKeys else { return }
            Reselect.field.keysPosted(count, startingIn: 0.02)
        }
        if !accessibility { controller.keysReachField = nil }
        controller.applySettings()
        field = ReselectField(app: app, honoursRanges: app != weChat)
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

    static func command(_ name: String) {
        let before = field.calls.count
        trigger()
        say("triggerCalls", field.calls[before...].joined(separator: " | "))
        say("afterTrigger", "\(field.text)|\(ReselectField.shown(field.selection))")
        say("selectionRead", controller.composer.selection?.text ?? "")
        type(name)
        pump(0.2)
        say("rows", controller.panelModel().rows.map { "\($0.label)|\($0.text)|\($0.comment)" }.joined(separator: " ¦ "))
    }

    static func click(_ name: String) {
        let rows = controller.panelModel().rows
        let index = rows.firstIndex { ($0.text + " " + $0.comment).lowercased().contains(name) } ?? 0
        say("clickedRow", index)
        let pointer = CandidatePanel.shared.view.pointer
        say("clickable", pointer.owner === controller && pointer.handlers.select != nil)
        pointer.clicked(index)
        pump(0.05)
    }

    static func settle(from before: Int, expecting expected: String) {
        say("settled", pump(30) { field.marked == nil && field.text == expected })
        pump(0.4)
        let calls = field.calls.indices.dropFirst(before)
        say("pickCalls", calls.map { field.calls[$0] }.joined(separator: " | "))
        say("callsDuringKey", calls.filter(duringKey.contains).map { field.calls[$0] }.joined(separator: " | "))
        say("selectBackwards", backwards.map(String.init).joined(separator: ","))
        say("returns", returns.joined(separator: ","))
        say("composing", controller.composer.isComposing)
        say("document", field.text)
        say("marked", field.markedText)
    }

    static func bold(clicking: Bool, expecting expected: String) {
        command("bold")
        let before = field.calls.count
        if clicking { click("bold") } else { press("\r", VirtualKey.returnKey) }
        settle(from: before, expecting: expected)
    }

    static func main() {
        let way = arguments.first ?? ""
        switch way {
        case "wechat-click":
            make(app: weChat)
            bold(clicking: true, expecting: wrapped)
        case "wechat-click-typeout":
            make(app: weChat, typeOut: true)
            bold(clicking: true, expecting: wrapped)
        case "wechat-return-typeout":
            make(app: weChat, typeOut: true)
            bold(clicking: false, expecting: wrapped)
        case "wechat-click-ai":
            make(app: weChat)
            command("improve")
            press("\r", VirtualKey.returnKey)
            if !controller.composer.isLevelTwo { press("\r", VirtualKey.returnKey) }
            say("choosing", pump(30) { controller.composer.phase == .choosing })
            let rows = controller.panelModel().rows
            say("choices", rows.map(\.text).joined(separator: " | "))
            let index = rows.firstIndex { $0.text == clipboard && $0.choice != nil } ?? -1
            say("clickedRow", index)
            say("clickedRowShown", rows.indices.contains(index) ? rows[index].text : "")
            let pointer = CandidatePanel.shared.view.pointer
            say("clickable", pointer.owner === controller && pointer.handlers.select != nil)
            let before = field.calls.count
            pointer.clicked(index)
            settle(from: before, expecting: clipboard)
        case "wechat-noax-return":
            make(app: weChat, accessibility: false)
            bold(clicking: false, expecting: selected + wrapped)
        case "wechat-noax-click":
            make(app: weChat, accessibility: false)
            bold(clicking: true, expecting: selected + wrapped)
        case "wechat-async", "wechat-async-noax":
            make(app: weChat, accessibility: way == "wechat-async")
            command("cbquote")
            let before = field.calls.count
            press("\r", VirtualKey.returnKey)
            settle(from: before, expecting: way == "wechat-async" ? clipboard : selected + clipboard)
        case "wechat-caret", "slack-caret":
            make(app: way == "wechat-caret" ? weChat : slack, text: "hi\nthere", selection: NSRange(location: 3, length: 0))
            command("mysig")
            let before = field.calls.count
            press("\r", VirtualKey.returnKey)
            settle(from: before, expecting: "hi\n\(signature)there")
        case "wechat-caret-esc":
            make(app: weChat, text: "hi\nthere", selection: NSRange(location: 3, length: 0))
            let before = field.calls.count
            trigger()
            for _ in 0..<3 where controller.composer.isComposing { press("\u{1B}", VirtualKey.escape) }
            settle(from: before, expecting: "hi\nthere")
        case "slack-return", "textedit-return":
            make(app: way == "slack-return" ? slack : textEdit)
            bold(clicking: false, expecting: wrapped)
        case "slack-click", "textedit-click":
            make(app: way == "slack-click" ? slack : textEdit)
            bold(clicking: true, expecting: wrapped)
        case "textedit-typeout":
            make(app: textEdit, typeOut: true)
            bold(clicking: false, expecting: wrapped)
        default:
            say("FAIL", "unknown way \(way)")
            exit(2)
        }
        exit(0)
    }
}

MainActor.assumeIsolated { Reselect.main() }
exit(0)
"""#
}
