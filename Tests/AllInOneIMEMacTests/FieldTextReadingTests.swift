import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

struct FieldTextReadingTests {
    struct Field: Sendable {
        let name: String
        var text = ""
        var length: Int
        var selected: NSRange
        var marked = NSRange(location: NSNotFound, length: 0)
        var reads = true

        func read(before: Int = 300, after: Int = 300) -> FieldText? {
            FieldTextReading.read(.init(length: length, selected: selected, marked: marked), before: before, after: after) {
                guard reads, $0.location != NSNotFound, NSMaxRange($0) <= (text as NSString).length else { return nil }
                return (text as NSString).substring(with: $0)
            }
        }
    }

    static let earlier = "earlier text in the field"
    static let notFound = NSRange(location: NSNotFound, length: 0)
    static func caret(_ at: Int) -> NSRange { NSRange(location: at, length: 0) }

    @Test(arguments: [
        Field(name: "an empty NSTextView", length: 0, selected: caret(0)),
        Field(name: "an NSTextView cleared by its app after 9 characters were typed", length: 0, selected: caret(0)),
        Field(name: "an empty <input> in Brave", length: 0, selected: caret(0)),
        Field(name: "a <textarea> in Brave cleared by its page", length: 0, selected: caret(0)),
        Field(name: "an empty NSTextView with marked text only", text: "nihao", length: 5, selected: caret(5),
              marked: NSRange(location: 0, length: 5)),
    ])
    func emptyFieldsReadAsEmpty(_ field: Field) {
        #expect(field.read() == FieldText(before: "", after: ""), "\(field.name)")
    }

    @Test(arguments: [
        Field(name: "an NSTextView, the caret at the end", text: earlier + " hello w", length: 33, selected: caret(33)),
        Field(name: "an NSTextView whose attributedSubstring(forProposedRange:) says nil (IMK reads attributedString())",
              text: earlier + " hello w", length: 33, selected: caret(33)),
        Field(name: "a <textarea> in Brave (no length told)", text: earlier + " hello w", length: 0, selected: caret(32)),
        Field(name: "a contenteditable in Brave (no length told)", text: earlier + " hello w", length: 0, selected: caret(32)),
        Field(name: "a Qt-like field (no attributedString(): no length told)", text: earlier + " hello w", length: 0,
              selected: caret(33)),
    ])
    func readableFieldsReadToTheCaret(_ field: Field) {
        let caret = field.selected.location
        let before = (field.text as NSString).substring(to: min(caret, (field.text as NSString).length))
        #expect(field.read()?.before == before, "\(field.name)")
    }

    @Test func aFieldClearedThenTypedIntoReadsWhatIsInItNow() {
        let field = Field(name: "an <input> in Brave cleared after \"hel\", then \"l\"", text: "l", length: 0, selected: Self.caret(1))
        #expect(field.read() == FieldText(before: "l", after: ""))
    }

    @Test(arguments: [
        Field(name: "a WeChat-like field (attributedString() empty, the caret told)", text: earlier + " hello w", length: 0,
              selected: caret(33), reads: false),
        Field(name: "a field of its own drawing that tells no caret (a game)", text: "hello w", length: 0, selected: notFound,
              reads: false),
        Field(name: "a field of its own drawing that tells a caret and no text", text: "hello w", length: 0, selected: caret(7),
              reads: false),
        Field(name: "a field that tells its length and reads nothing back", text: "hello w", length: 7, selected: caret(7),
              reads: false),
        Field(name: "an app with no text field focused", length: 2_147_483_647,
              selected: NSRange(location: NSNotFound, length: NSNotFound), reads: false),
    ])
    func unreadableFieldsReadAsNothing(_ field: Field) {
        #expect(field.read() == nil, "\(field.name)")
    }

    @Test func markedTextOfNoLengthIsNone() {
        let text = String(repeating: "a", count: 40)
        let field = Field(name: "Notes", text: text, length: 40, selected: Self.caret(20), marked: Self.caret(20))
        #expect(field.read(before: 5, after: 5) == FieldText(before: String(repeating: "a", count: 10),
                                                              after: String(repeating: "a", count: 10)))
    }

    @Test func noLengthToldKeepsTheLimit() {
        let text = String(repeating: "b", count: 100)
        let field = Field(name: "Brave", text: text, length: 0, selected: Self.caret(100))
        #expect(field.read(before: 10, after: 10) == FieldText(before: String(repeating: "b", count: 20), after: ""))
    }

    private func readInChrome(caret: Int, nearCaret: Int?) -> FieldText? {
        let text = String((0..<caret).map { Character(String($0 % 10)) })
        return FieldTextReading.read(.init(length: 0, selected: Self.caret(caret)), before: 1500, after: 1500, nearCaret: nearCaret) {
            guard $0.location >= max(0, caret - 100), NSMaxRange($0) <= caret else { return nil }
            return (text as NSString).substring(with: $0)
        }
    }

    @Test(arguments: [84, 100, 101, 114, 5000])
    func aPageThatTellsOnlyTheTextNearItsCaretIsReadNearIt(caret: Int) {
        let near = readInChrome(caret: caret, nearCaret: FieldTextReading.toldAroundTheCaret)
        #expect(near?.before.count == min(caret, 100) && near?.before.last == Character(String((caret - 1) % 10)))
        #expect((readInChrome(caret: caret, nearCaret: nil) != nil) == (caret <= 100), "the other readings stay as they are")
    }

    @Test(arguments: [
        Field(name: "\"hellox world\" in Brave, the caret after the x", text: "hellox world", length: 0, selected: caret(6)),
        Field(name: "\"hello\" in Brave, the caret at the start", text: "hello", length: 0, selected: caret(0)),
    ])
    func noLengthToldReadsTheTextAfterTheCaret(_ field: Field) {
        let after = (field.text as NSString).substring(from: field.selected.location)
        let read = field.read()
        #expect(read?.before == (field.text as NSString).substring(to: field.selected.location), "\(field.name)")
        #expect(read?.after.isEmpty == false && after.hasPrefix(read?.after ?? "\u{0}"), "\(field.name)")
    }

    @Test func noLengthToldReadsAfterTheMarkedTextOrTheSelection() {
        let draft = Field(name: "only a marked @reply draft in Brave", text: "@reply", length: 0, selected: Self.caret(6),
                          marked: NSRange(location: 0, length: 6))
        #expect(draft.read() == FieldText(before: "", after: ""))
        let selection = Field(name: "a selection inside \"hello world\" in Brave", text: "hello world", length: 0,
                              selected: NSRange(location: 6, length: 5))
        #expect(selection.read() == FieldText(before: "hello ", after: ""))
        let middle = Field(name: "\"wor\" selected in \"hello world\" in Brave", text: "hello world", length: 0,
                           selected: NSRange(location: 6, length: 3))
        #expect(middle.read()?.before == "hello " && middle.read()?.after.hasPrefix("l") == true)
    }

    @Test(arguments: [1, 2, 3, 7, 50, 399, 400])
    func noLengthToldReadsTheWholeSuffix(_ restLength: Int) {
        let rest = " " + String(repeating: "x", count: restLength)
        let field = Field(name: "Brave", text: "hello" + rest, length: 0, selected: Self.caret(5))
        #expect(field.read(before: 300, after: 300)?.after == String(rest.prefix(600)))
    }

    @Test func aFullSpanAfterTheCaretIsReadAtOnce() {
        let text = "hello" + String(repeating: "x", count: 2000)
        var calls = 0
        let read = FieldTextReading.read(.init(length: 0, selected: Self.caret(5)), before: 300, after: 300) {
            calls += 1
            guard NSMaxRange($0) <= (text as NSString).length else { return nil }
            return (text as NSString).substring(with: $0)
        }
        #expect(read == FieldText(before: "hello", after: String(repeating: "x", count: 600)) && calls == 3, "\(calls) reads")
    }
}
