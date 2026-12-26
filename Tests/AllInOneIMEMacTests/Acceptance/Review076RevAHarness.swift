enum Review076RevAHarness {
    static let stubs = #"""
#include <stdint.h>
// No Accessibility of the Mac's own (nothing read of its apps; the harness says itself whether keys posted reach its
// field); secure input off; no key ever posted (one posted to the session is handed to the harness instead, which
// moves its own field as the key would: `reva_event_posted`); no key tap made.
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

// MARK: - Review076RevAAcceptanceTests' child (in place of main.swift's dispatch)

signal(SIGTERM, SIG_DFL)
Platform.current.secrets = .inMemory()

/// The on-device model's stand-in (nothing sent anywhere): three versions of the selection improved, at once.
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

/// A key the input method posted (the C stand-in for `CGEventPost` hands it over, the key not posted): → or ← with no
/// modifier reaches the field a moment later, as on a Mac with Accessibility: → (`putInAfterWait` collapsing the
/// selection the field still has) moves its caret to the selection's end, ← to its start, or a character back from a
/// caret. Shift+← comes through `selectBackwards` instead.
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

/// How a field takes a replacement range. WeChat 4.2's message box: a range, `insertText`'s and `setMarkedText`'s alike,
/// only where it is what the field has selected now (else the text goes in place of the marked text, else of what is
/// selected); it tells no length and, empty, no selection. `honours`: every range (Slack's, TextEdit's fields). `appends`:
/// an insert's range ignored, the text put in after what is selected, the selected text kept (an app whose field doesn't
/// take a result in place of the selection); a mark's range honoured.
enum RangeHandling { case weChat, honours, appends }

/// A text field at the IMK level, its marked text part of its text. Shift+← moves the selection's start back a
/// character, its end staying. Every mark and insert is kept in `calls`, with what was selected then.
final class RevAField: NSObject, IMKTextInput {
    let app: String
    let handling: RangeHandling
    var text = ""
    var selection = NSRange(location: 0, length: 0)
    var marked: NSRange?
    private(set) var calls: [String] = []
    /// What each call in `calls` put in or marked, and the range it asked for.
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
    /// Apps of the test's own whose fields put a result in after the selection (`RangeHandling.appends`): a Mac app's,
    /// and one built on Electron.
    static let appends = "com.example.appends-native", appendsElectron = "com.example.appends-electron"
    static let selected = "hello wrold", wrapped = "**hello wrold**", signature = "Best wishes", cursorResult = "[hello wrold]!"
    static var controller: AllInOneIMEInputController!
    static var field: RevAField!
    /// What the controller asked of `selectBackwards`, and when the field follows the Shift+← keys it stands for: soon (a
    /// key every 5 ms from 20 ms on), late (from 300 ms on: a long selection, a busy app), or never.
    static var backwards: [Int] = []
    enum Follow { case soon, late, held, never }
    static var follow = Follow.soon
    static var heldKeys = 0
    /// The keys posted go to another field now (the focus moved): this one no longer follows them.
    static var keysGoElsewhere = false
    /// Accessibility allowed: keys posted reach the field, and a key comes at the key tap first.
    static var accessibility = true
    /// A key being answered as the app handed it over (IMK's `handle`), not at the key tap.
    static var handedOver = false
    /// Each ⏎ pressed: where it was answered and whether it was taken ("tap" taken at the key tap, which keeps it from
    /// the app; "taken" by the input method as the app handed it over; "passed" to the app), and what the field got
    /// during it: text marked ("marked"), else text of two UTF-16 units or more inserted with no range ("inserted"), else nothing that
    /// keeps it from the page ("nothing"). The calls made during each.
    static var returns: [String] = []
    static var returnCalls: [String] = []
    /// The places in `field.calls` of the calls made while a key was being answered.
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

    /// A key at the key tap, as KeyGuard hands it to the controller (`keyAtTap`): nil where the tap leaves it to the app.
    /// IMK takes no client but its own proxy, so here (no server) the controller has none of IMK's (`client()` nil) and
    /// `keyAtTap` would leave every key: its own gate instead (nothing of ours marked, the panel showing; no ghost text,
    /// no ⌃V or ⌘V here), and the key answered as `keyAtTap` answers it (`atTap`, `handleKeyDown`).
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

    /// A key down as it comes: with Accessibility at the key tap first; where the tap doesn't take it, or without
    /// Accessibility (no tap), as AppKit hands it over (`handle(_:client:)`). Whether it was taken, and where.
    static func deliver(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags) -> (taken: Bool, atTap: Bool) {
        if accessibility, atTap(characters, code, flags) == true { return (true, true) }
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                     windowNumber: 0, context: nil, characters: characters, charactersIgnoringModifiers: characters,
                                     isARepeat: false, keyCode: code)!
        handedOver = true
        defer { handedOver = false }
        return (controller.handle(event, client: field), false)
    }

    /// A key pressed: one the input method doesn't take is the app's (a printable one typed, ↑ the caret to the start).
    static func press(_ characters: String, _ code: UInt16, _ flags: NSEvent.ModifierFlags = [], turnsRunLoop: Bool = true) {
        let before = field.calls.count
        let (taken, tap) = deliver(characters, code, flags)
        duringKey.formUnion(before..<field.calls.count)
        if code == VirtualKey.returnKey {
            let during = field.calls.indices.dropFirst(before)
            let marked = during.contains { field.calls[$0].hasPrefix("mark ") && !field.texts[$0].isEmpty }
            // An insert with a real range goes in "as it comes" (the page gets ⏎ itself): only one with none keeps it.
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

    /// A → or ← posted to the field (`revaEventPosted`), unless the keys go elsewhere now: → collapses its selection to
    /// its end; ← to its start, or moves a caret a character back.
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
