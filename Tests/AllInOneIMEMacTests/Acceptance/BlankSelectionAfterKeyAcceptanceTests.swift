import Foundation
import Testing

struct BlankSelectionAfterKeyAcceptanceTests {
    typealias Field = BlankSelectionChild.Field

    static func reads(_ selections: [String]) throws -> [(selected: String, read: BlankSelectionChild.Report)] {
        let fields = selections.map { Field(app: "com.google.Chrome", text: "one\($0)two", start: 3, selected: $0) }
        return Array(zip(selections, try BlankSelectionChild.read(fields)))
    }

    @Test func aSelectionOfOnlyBlanksReadAfterTheKeyIsAnAnswerOfItsOwn() throws {
        for (blank, read) in try Self.reads(["\n", " ", " \n\t", "   ", "\u{A0}"]) {
            #expect(read.native == blank, "in an app of the Mac: \(blank.debugDescription) read as \(read.native.debugDescription)")
            #expect(read.chromium == blank, "in an Electron app: \(blank.debugDescription) read as \(read.chromium.debugDescription)")
            #expect(read.browser == blank, "in a browser: \(blank.debugDescription) read as \(read.browser.debugDescription)")
        }
    }

    @Test func wordsAreReadAsBeforeAndWhereNothingIsSelectedThereIsNoAnswer() throws {
        for (words, read) in try Self.reads(["a", " a ", "two words"]) {
            #expect(read.native == words && read.chromium == words && read.browser == words, "\(words.debugDescription): \(read)")
        }
        for (_, read) in try Self.reads([""]) { #expect(read.native == nil && read.chromium == nil && read.browser == nil, "\(read)") }
    }
}
