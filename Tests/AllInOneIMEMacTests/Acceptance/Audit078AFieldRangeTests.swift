import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Foundation
import InputMethodKit
import Testing

// Reproductions for the 0.7.8 audit's C3, written from the audit's text by the independent test author (AGENTS.md rules 11
// and 20). The ranges a field's app reports through InputMethodKit (`selectedRange()`, `markedRange()`) come from any app,
// buggy ones too: a negative length (an unsigned underflow, 0 - 1 as NSUInteger, seen as an Int), a length just short of
// NSNotFound with a real location, a location near Int.max, one that is negative as an Int. The helpers that turn them
// into Swift ranges or end offsets (`location..<NSMaxRange(range)`, `length - end`, `start - span`) trap ("Range requires
// lowerBound <= upperBound", arithmetic overflow), and a trap in the input method takes typing in every app down with it.
// Expected: no reported range crashes them; one that doesn't add up is none told (nil, unknown, unreadable), and
// well-formed ones read as before (the controls at the end, which pass today).
//
// NSMaxRange is Foundation's C inline function: it wraps (Int.max - 1 + 5 is Int.min + 3), it doesn't trap; what traps is
// the range or the subtraction made of what it gives. So `FieldAnchor.caretRect`, which only passes NSMaxRange's value on
// to the field, doesn't trap today (its test is a guard that passes today), nor does `FieldReading.selection(in:)` itself:
// it hands the range on, and `FieldReading.read` traps on it.
//
// Each crash runs in a child process (Swift Testing's exit test): the test fails with the child's crash instead of taking
// the test run down, and passes once the child exits cleanly.

struct Audit078AFieldRangeTests {
    /// A range as an app reports it, by what is wrong with it.
    struct Told: Sendable, CustomTestStringConvertible {
        let name: String
        let location: Int
        let length: Int
        var testDescription: String { name }

        init(_ name: String, _ location: Int, _ length: Int) {
            (self.name, self.location, self.length) = (name, location, length)
        }
    }

    /// Ranges whose end (`location + length`, wrapped) is before their start: `FieldReading.range` traps on each.
    static let endBeforeStart: [Told] = [
        Told("a negative length (0 - 1 as NSUInteger)", 5, -1),
        Told("a location near Int.max", Int.max - 1, 5),
        Told("a real location, a length just short of NSNotFound", 7, NSNotFound - 1),
    ]

    // MARK: FieldReading.range(_:)

    /// `FieldReading.range` of a range that doesn't add up is none (nil), never a trap. (Fails today: the child dies of
    /// "Range requires lowerBound <= upperBound", `location..<NSMaxRange(range)` with the end before the start.)
    @Test(arguments: endBeforeStart)
    func aRangeThatDoesntAddUpIsNone(_ told: Told) async {
        let (location, length) = (told.location, told.length)
        await #expect(processExitsWith: .success, "FieldReading.range of \(told.name)") {
            [location = location as Int, length = length as Int] in
            exit(FieldReading.range(NSRange(location: location, length: length)) == nil ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    /// The selected range the field tells, read with a key (`context(in:wants:)`, `.selectedRange`) and once typing
    /// pauses (`contextAfterPause`): a negative length is no range told. (Fails today: the child dies of "Range requires
    /// lowerBound <= upperBound" in `FieldReading.range`.)
    @Test(arguments: ["a key", "a pause"])
    func aNegativeSelectedLengthIsReadAsNoRange(_ when: String) async {
        await #expect(processExitsWith: .success, "the selected range read with \(when)") { [when] in
            let none = await MainActor.run {
                let field = Audit078AField(text: "hello world", selected: NSRange(location: 5, length: -1), length: 11)
                let reading = FieldReading(isTerminal: { _ in false }, secureInputActive: { false })
                let context = when == "a key"
                    ? reading.context(in: field) { _ in [.selectedRange] }
                    : reading.contextAfterPause(in: field, id: 1)
                return context.selectedRange == nil
            }
            exit(none ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    // MARK: The selection FieldReading reads

    /// A selection that runs past Int.max (its location near it), its app reading back text for it as a buggy app may:
    /// no selection, never a trap. (Fails today: `selection(in:)` passes it on, and `read(_:of:into:)` dies making
    /// `read.range.location..<NSMaxRange(read.range)` of it: "Range requires lowerBound <= upperBound".)
    @Test func aSelectionPastIntMaxIsNoSelection() async {
        await #expect(processExitsWith: .success, "the selection read with a key") {
            let none = await MainActor.run {
                let field = Audit078AField(selected: NSRange(location: Int.max - 1, length: 5), elsewhere: "hello")
                let reading = FieldReading(isTerminal: { _ in false }, secureInputActive: { false })
                return reading.context(in: field) { _ in [.selection] }.selection == nil
            }
            exit(none ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    // MARK: FieldTextReading.read

    /// Carets that don't add up in a field that tells its length: past Int.max, and a location negative as an Int.
    static let caretsThatDontAddUp: [Told] = [
        Told("a selection past Int.max", Int.max - 1, 5),
        Told("a location negative as an Int (2^63 as NSUInteger)", Int.min, 0),
    ]

    /// The text around a caret that doesn't add up, in a field that tells its length (11) and reads back text for any
    /// range: it can't be read (nil), never a trap. (Fails today: the child dies of an arithmetic overflow, `length - end`
    /// past Int.max for the first, `start - span` below Int.min for the second.)
    @Test(arguments: caretsThatDontAddUp)
    func aCaretThatDoesntAddUpReadsNoText(_ told: Told) async {
        let (location, length) = (told.location, told.length)
        await #expect(processExitsWith: .success, "the text around \(told.name)") { [location = location as Int, length = length as Int] in
            let signals = FieldTextReading.Signals(length: 11, selected: NSRange(location: location, length: length))
            let text = FieldTextReading.read(signals, before: 300, after: 300) { _ in "hello world" }
            exit(text == nil ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    /// The same through IMK (`read(from:before:after:purpose:…)`, as autocomplete and `@reply` read a field): a selection
    /// past Int.max reads no text. (Fails today: arithmetic overflow, as above.)
    @Test func aFieldsSelectionPastIntMaxReadsNoText() async {
        await #expect(processExitsWith: .success, "the text around a field's selection past Int.max") {
            let none = await MainActor.run {
                let field = Audit078AField(text: "hello world", selected: NSRange(location: Int.max - 1, length: 5), length: 11,
                                           elsewhere: "hello world")
                return FieldTextReading.read(from: field, before: 300, after: 300, purpose: "a test",
                                             secureInputActive: { false }, isTerminal: { _ in false }) == nil
            }
            exit(none ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    /// Marked text past Int.max beside a caret that adds up (at 3 of "hello world"): read by the caret, or not at all,
    /// never a trap. (Fails today: the marked range is gone by, and the child dies of an arithmetic overflow, `length -
    /// end`.)
    @Test func markedTextPastIntMaxDoesntCrashTheRead() async {
        await #expect(processExitsWith: .success, "the text around marked text past Int.max") {
            let signals = FieldTextReading.Signals(length: 11, selected: NSRange(location: 3, length: 0),
                                                   marked: NSRange(location: Int.max - 1, length: 5))
            let text = FieldTextReading.read(signals, before: 300, after: 300) { range in
                Audit078AField.read("hello world", range) ?? "hello world"
            }
            exit(text == nil || text == FieldText(before: "hel", after: "lo world") ? EXIT_SUCCESS : EXIT_FAILURE)
        }
    }

    // MARK: FieldAnchor.caretRect(_:)

    /// The caret's rect where the marked range doesn't add up (past Int.max, a length of NSNotFound with a real location,
    /// a negative length). Passes today (NSMaxRange wraps, and the wrapped offset is only passed on to the field): a guard
    /// that a fix doesn't bring a trap here.
    @Test func markedTextThatDoesntAddUpDoesntCrashTheCaretsRect() async {
        await #expect(processExitsWith: .success, "the caret's rect by marked text that doesn't add up") {
            await MainActor.run {
                for marked in [NSRange(location: Int.max - 1, length: 5), NSRange(location: 7, length: NSNotFound),
                               NSRange(location: 5, length: -1)] {
                    let field = Audit078AField(text: "hello world", selected: NSRange(location: 3, length: 0), marked: marked,
                                               length: 11)
                    _ = FieldAnchor.caretRect(field)
                }
            }
            exit(EXIT_SUCCESS)
        }
    }

    // MARK: Controls (pass today): well-formed ranges read as before

    @Test func wellFormedRangesReadAsBefore() {
        #expect(FieldReading.range(NSRange(location: 3, length: 4)) == 3..<7)
        #expect(FieldReading.range(NSRange(location: 0, length: 0)) == 0..<0)
        #expect(FieldReading.range(NSRange(location: 12, length: 0)) == 12..<12)
        #expect(FieldReading.range(NSRange(location: NSNotFound, length: 0)) == nil)
        #expect(FieldReading.range(NSRange(location: 7, length: NSNotFound)) == nil)
    }

    @MainActor
    @Test func aWellFormedSelectionReadsAsBefore() {
        let field = Audit078AField(text: "hello world", selected: NSRange(location: 2, length: 5), length: 11)
        let reading = FieldReading(isTerminal: { _ in false }, secureInputActive: { false })
        let context = reading.context(in: field) { _ in [.selectedRange, .selection] }
        #expect(context.selectedRange == 2..<7)
        #expect(context.selection == Composer.Selection(text: "llo w", range: 2..<7))
    }

    @Test func wellFormedCaretsReadTheirTextAsBefore() {
        func read(_ selected: NSRange, marked: NSRange = NSRange(location: NSNotFound, length: 0), length: Int = 11) -> FieldText? {
            FieldTextReading.read(.init(length: length, selected: selected, marked: marked), before: 300, after: 300) {
                Audit078AField.read("hello world", $0)
            }
        }
        #expect(read(NSRange(location: 5, length: 0)) == FieldText(before: "hello", after: " world"))
        #expect(read(NSRange(location: 2, length: 3)) == FieldText(before: "he", after: " world"))
        #expect(read(NSRange(location: 5, length: 0), marked: NSRange(location: 0, length: 5)) == FieldText(before: "", after: " world"))
        #expect(read(NSRange(location: 11, length: 0), length: 0) == FieldText(before: "hello world", after: ""), "no length told")
    }

    @MainActor
    @Test func aWellFormedCaretsRectIsAsBefore() {
        let field = Audit078AField(text: "hello world", selected: NSRange(location: 3, length: 0), marked: NSRange(location: 0, length: 5),
                                   length: 11)
        #expect(FieldAnchor.caretRect(field) == Audit078AField.rect(at: 5), "at the marked text's end")
        let caret = Audit078AField(text: "hello world", selected: NSRange(location: 3, length: 0), length: 11)
        #expect(FieldAnchor.caretRect(caret) == Audit078AField.rect(at: 3), "at the caret")
    }
}

/// A field whose app tells whatever it is given: `selectedRange()`, `markedRange()`, `length()`. It reads its `text` back
/// for a range inside it, and `elsewhere` for any other (nil; or, a buggy app, some text whatever is asked), and tells a
/// rect for any range (`rect(at:)`).
final class Audit078AField: NSObject, IMKTextInput {
    let text: String
    let selected: NSRange
    let marked: NSRange
    let told: Int
    let elsewhere: String?

    init(text: String = "", selected: NSRange, marked: NSRange = NSRange(location: NSNotFound, length: 0), length: Int = 0,
         elsewhere: String? = nil) {
        (self.text, self.selected, self.marked, self.told, self.elsewhere) = (text, selected, marked, length, elsewhere)
    }

    /// `text` in `range`, where all of the range is in it (checked without overflowing); nil otherwise.
    static func read(_ text: String, _ range: NSRange) -> String? {
        let total = (text as NSString).length
        guard range.location != NSNotFound, range.location >= 0, range.length >= 0, range.location <= total,
              range.length <= total - range.location else { return nil }
        return (text as NSString).substring(with: range)
    }

    /// The rect the field tells for a range at `location`.
    static func rect(at location: Int) -> CGRect { CGRect(x: 100 + CGFloat(location) * 8, y: 500, width: 1, height: 18) }

    func selectedRange() -> NSRange { selected }
    func markedRange() -> NSRange { marked }
    func length() -> Int { told }
    func attributedSubstring(from range: NSRange) -> NSAttributedString! {
        (Self.read(text, range) ?? elsewhere).map { NSAttributedString(string: $0) }
    }
    func string(from range: NSRange, actualRange: NSRangePointer!) -> String! { Self.read(text, range) ?? elsewhere }
    func firstRect(forCharacterRange aRange: NSRange, actualRange: NSRangePointer!) -> NSRect { Self.rect(at: aRange.location) }
    func attributes(forCharacterIndex index: Int, lineHeightRectangle lineRect: UnsafeMutablePointer<NSRect>!) -> [AnyHashable: Any]! {
        [:]
    }
    func characterIndex(for point: NSPoint, tracking mappingMode: IMKLocationToOffsetMappingMode,
                        inMarkedRange: UnsafeMutablePointer<ObjCBool>!) -> Int { NSNotFound }
    func insertText(_ string: Any!, replacementRange: NSRange) {}
    func setMarkedText(_ string: Any!, selectionRange: NSRange, replacementRange: NSRange) {}
    func validAttributesForMarkedText() -> [Any]! { [] }
    func overrideKeyboard(withKeyboardNamed keyboardUniqueName: String!) {}
    func selectMode(_ modeIdentifier: String!) {}
    func supportsUnicode() -> Bool { true }
    func bundleIdentifier() -> String! { "com.example.field" }
    func windowLevel() -> CGWindowLevel { CGWindowLevelForKey(.normalWindow) }
    func supportsProperty(_ property: TSMDocumentPropertyTag) -> Bool { false }
    func uniqueClientIdentifierString() -> String! { "audit-078a-field" }
}
