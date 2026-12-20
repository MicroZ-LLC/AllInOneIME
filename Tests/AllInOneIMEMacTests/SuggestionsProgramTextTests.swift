import Foundation
import Testing

struct SuggestionsProgramTextTests {
    @Test func theEditorSaysWhenTheProgramRunsAsTheCoreDoes() throws {
        let url = StringCatalogTests.root.appendingPathComponent("Sources/AllInOneIME/CommandEditor.swift")
        let source = try String(contentsOf: url, encoding: .utf8)
        #expect(source.contains("UIText.suggestionsProgramRuns(on: .mac)"))
        #expect(!source.contains("when you type the prefix"))
    }
}
