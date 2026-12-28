import Testing
@testable import AllInOneIMECore

struct JapaneseInputNoteTests {
    private func help(_ languages: [Language], code: String?) -> String {
        var config = Config.default
        config.inputLanguages = languages
        config.codingLanguage = code
        return UIText.inputLanguagesHelp(config)
    }

    @Test func theNoteIsUnderTheTitleOnceTheAddMenuIsOff() {
        let note = UIText.japaneseInputNote, five = Language.allCases, four = Array(five.dropLast())
        #expect(five.count == Config.maxInputLanguages && four.contains(.chinese))
        #expect(help(five, code: "python").hasSuffix("\n" + note))
        #expect(!help(five, code: nil).contains(note))
        #expect(!help(four, code: "python").contains(note))
    }
}
