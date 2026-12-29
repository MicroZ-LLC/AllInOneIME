enum Review076RevAHarness {
    static let stubs = #"""
#include <stdint.h>
unsigned char AXIsProcessTrusted(void) { return 0; }
unsigned char AXIsProcessTrustedWithOptions(const void *options) { return 0; }
unsigned char IsSecureEventInputEnabled(void) { return 0; }
extern void reva_event_posted(void *event);
void CGEventPost(uint32_t tap, void *event) { reva_event_posted(event); }
void CGEventPostToPid(int pid, void *event) {}
void CGEventPostToPSN(void *psn, void *event) {}
void *CGEventTapCreate(uint32_t tap, uint32_t place, uint32_t options, uint64_t mask, void *callback, void *info) { return 0; }
"""#

    static let swift = swiftA + swiftB + Review076RevFix1bHarness.swift

    static let swiftA = #"""

signal(SIGTERM, SIG_DFL)
Platform.current.secrets = .inMemory()

struct RevAModel: AppleModelBackend {
    var availability: AppleModelAvailability { .available }
    var contextSize: Int { 4096 }
    var supportedLanguages: Set<String> { ["en", "zh"] }
    func respond(to request: AppleModelRequest) -> AsyncThrowingStream<AppleModelSnapshot, Error> {
        AsyncThrowingStream { continuation in
            let versions = ["Hello, world.", "Hello, world!", "Hello there, world."]
            let text = (versions.map { "EN: \($0)" } + versions.map { "ZH: \($0)" }).joined(separator: "\n")
            continuation.yield(AppleModelSnapshot(text: text))
            continuation.finish()
        }
    }
}
Platform.current.onDeviceModel = RevAModel()

@_cdecl("reva_event_posted")
func revaEventPosted(_ pointer: UnsafeMutableRawPointer?) {
    guard let pointer else { return }
    let event = Unmanaged<CGEvent>.fromOpaque(pointer).takeUnretainedValue()
    let held = event.flags.intersection([.maskShift, .maskCommand, .maskAlternate, .maskControl])
    let code = event.getIntegerValueField(.keyboardEventKeycode)
    guard event.type == .keyDown, held.isEmpty, code == Int64(VirtualKey.right) || code == Int64(VirtualKey.left) else { return }
    let right = code == Int64(VirtualKey.right)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { MainActor.assumeIsolated { RevA.posted(right: right) } }
}

enum RangeHandling { case weChat, honours, appends }

final class RevAField: NSObject, IMKTextInput {
    let app: String
    let handling: RangeHandling
    var text = ""
    var selection = NSRange(location: 0, length: 0)
    var marked: NSRange?
    private(set) var calls: [String] = []
    private(set) var texts: [String] = []
    private(set) var ranges: [NSRange] = []

    init(app: String, handling: RangeHandling) {
        self.app = app
        self.handling = handling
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
        fits(range) && (handling != .weChat || range == selection) ? range : marked ?? selection
    }

    private func record(_ what: String, _ string: String, _ range: NSRange) {
        calls.append("\(what) \(string)@\(Self.shown(range)) [selected \(Self.shown(selection))]")
        texts.append(string)
        ranges.append(range)
    }

    func insertText(_ string: Any!, replacementRange: NSRange) {
        takeKeysDue()
        let s = Self.plain(string)
        record("insert", s, replacementRange)
        let range = handling == .appends && fits(replacementRange)
            ? marked ?? NSRange(location: NSMaxRange(selection), length: 0) : place(for: replacementRange)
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

    func takeKeysDue() {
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

    private(set) var selectionReads = 0

    func selectedRange() -> NSRange {
        takeKeysDue()
        selectionReads += 1
        if handling == .weChat, text.isEmpty { return NSRange(location: NSNotFound, length: NSNotFound) }
        return selection
    }
    func markedRange() -> NSRange { marked ?? NSRange(location: NSNotFound, length: 0) }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        fits(range) ? NSAttributedString(string: (text as NSString).substring(with: range)) : nil
    }
    func length() -> Int { handling == .weChat ? 0 : (text as NSString).length }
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
    func uniqueClientIdentifierString() -> String! { "review076-reva-\(app)" }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { nil }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect {
        NSRect(x: 420, y: 560, width: 1, height: 18)
    }
}

@MainActor
enum RevA {
    static let weChat = "com.tencent.xinWeChat", slack = "com.tinyspeck.slackmacgap", textEdit = "com.apple.TextEdit"
    static let appends = "com.example.appends-native", appendsElectron = "com.example.appends-electron"
    static let selected = "hello wrold", wrapped = "**hello wrold**", signature = "Best wishes", cursorResult = "[hello wrold]!"
    static var controller: AllInOneIMEInputController!
    static var field: RevAField!
    static var backwards: [Int] = []
    enum Follow { case soon, late, held, never }
    static var follow = Follow.soon
    static var heldKeys = 0
    static var keysGoElsewhere = false
    static var accessibility = true
    static var handedOver = false
    static var returns: [String] = []
    static var returnCalls: [String] = []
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

    static func atTap(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags) -> Bool? {
        guard let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true) else { return nil }
        var asked: CGEventFlags = []
        if flags.contains(.shift) { asked.insert(.maskShift) }
        if flags.contains(.control) { asked.insert(.maskControl) }
        if flags.contains(.option) { asked.insert(.maskAlternate) }
        if flags.contains(.command) { asked.insert(.maskCommand) }
        event.flags = asked
        let units = Array(characters.utf16)
        event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
        if controller.client() != nil { return controller.keyAtTap(event) }
        guard !controller.hasMarkedText, CandidatePanel.shared.isShowing, let key = NSEvent(cgEvent: event) else { return nil }
        controller.atTap = true
        defer { controller.atTap = false }
        return controller.handleKeyDown(key, client: field)
    }

    static func deliver(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags) -> (taken: Bool, atTap: Bool) {
        if accessibility, atTap(characters, code, flags) == true { return (true, true) }
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                     windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                     isARepeat: false, keyCode: code)!
        handedOver = true
        defer { handedOver = false }
        return (controller.handle(event, client: field), false)
    }

    static func press(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = [], turnsRunLoop: Bool = true) {
        let before = field.calls.count
        let (taken, tap) = deliver(characters, code, flags)
        duringKey.formUnion(before..<field.calls.count)
        if code == VirtualKey.returnKey {
            let during = field.calls.indices.dropFirst(before)
            let marked = during.contains { field.calls[$0].hasPrefix("mark ") && !field.texts[$0].isEmpty }
            let inserted = during.contains {
                field.calls[$0].hasPrefix("insert ") && field.texts[$0].utf16.count >= 2 && field.ranges[$0].location == NSNotFound
            }
            returns.append("\(tap ? "tap" : taken ? "taken" : "passed") \(marked ? "marked" : inserted ? "inserted" : "nothing")")
            returnCalls.append(during.map { field.calls[$0] }.joined(separator: " + "))
        }
        if !taken {
            if code == VirtualKey.up {
                field.selection = NSRange(location: 0, length: 0)
            } else if characters.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value < 0xF700 }) {
                field.insertText(characters, replacementRange: NSRange(location: NSNotFound, length: 0))
            }
        }
        if turnsRunLoop { pump(0.05) }
    }

    static var postedRights = 0, postedLefts = 0
    static func posted(right: Bool) {
        if right { postedRights += 1 } else { postedLefts += 1 }
        guard !keysGoElsewhere else { return }
        field.takeKeysDue()
        let now = field.selection
        if right {
            field.selection = NSRange(location: NSMaxRange(now), length: 0)
        } else {
            let before = (field.text as NSString).substring(to: now.location)
            field.selection = NSRange(location: now.length > 0 ? now.location : before.dropLast().utf16.count, length: 0)
        }
    }

    static func trigger() { press("~", 0x32, .shift) }
    static func type(_ letters: String) { for ch in letters { press(String(ch), SelfTest.keyCodes[ch] ?? 0) } }
}
"""#
}
