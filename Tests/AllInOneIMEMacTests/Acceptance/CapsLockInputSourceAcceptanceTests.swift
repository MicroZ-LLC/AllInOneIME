import Foundation
import Testing

struct CapsLockInputSourceAcceptanceTests {
    private let group = InputSourceGroupTests()

    @Test func capsLockKeepsAllInOneIMEInTheEnglishInputSourceGroup() throws {
        try group.theInputMethodIsListedUnderEnglish()
        let plist = try group.inputMethodPlist()
        #expect(plist["TISIntendedLanguage"] as? String == "en")
        #expect((plist["tsInputMethodCharacterRepertoireKey"] as? [String])?.first == "Latn")
    }

    @Test func capsLockDoesNotCreateAnotherInputSource() throws {
        try group.theInputSourceKeepsItsID()
        let plist = try group.inputMethodPlist()
        #expect(plist["ComponentInputModeDict"] == nil)
        #expect(plist["tsInputModeListKey"] == nil)
    }
}
