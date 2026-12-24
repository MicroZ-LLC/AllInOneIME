import Foundation
import Testing

struct BlankSelectionWordsGoInAcceptanceTests {
    typealias Field = BlankSelectionChild.Field

    static func field(_ text: String, _ start: Int, _ selected: String) -> Field {
        Field(app: "com.google.Chrome", text: text, start: start, selected: selected, typed: "@tr hello")
    }

    @Test func overASelectionOfOnlyBlanksTheWordsTypedAfterTheMagicKeyGoIn() throws {
        let fields = [Self.field("one   two", 3, "   "), Self.field("Hi\n\nBob", 2, "\n\n"), Self.field("a b", 1, " ")]
        let read = try BlankSelectionChild.read(fields)
        #expect(read.allSatisfy { $0.askedAfterTheKey }, "the selection was not read after the key")
        #expect(read.map(\.text) == ["one@tr hellotwo", "Hi@tr helloBob", "a@tr hellob"])
    }

    @Test func aSelectionWithWordsStaysAsItIsWhereTheCommandIsLeft() throws {
        let fields = [Self.field("one more two", 4, "more"), Self.field("one more two", 3, " more ")]
        #expect(try BlankSelectionChild.read(fields).map(\.text) == ["one more two", "one more two"])
    }
}
