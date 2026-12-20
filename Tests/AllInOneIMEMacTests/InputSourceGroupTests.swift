import Foundation
import Testing

struct InputSourceGroupTests {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    func inputMethodPlist() throws -> [String: Any] {
        let data = try Data(contentsOf: root.appendingPathComponent("Resources/Info.plist"))
        return try #require(try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    @Test func theInputMethodIsListedUnderEnglish() throws {
        let plist = try inputMethodPlist()
        #expect(plist["TISIntendedLanguage"] as? String == "en",
                "AllInOneIME must stay under English in Input Sources (owner's rule); TISIntendedLanguage is \(String(describing: plist["TISIntendedLanguage"]))")
        let repertoire = plist["tsInputMethodCharacterRepertoireKey"] as? [String]
        #expect(repertoire?.first == "Latn",
                "the first script names the group: Latn keeps it under English; it is \(String(describing: repertoire))")
    }

    @Test func theInputSourceKeepsItsID() throws {
        let plist = try inputMethodPlist()
        #expect(plist["TISInputSourceID"] as? String == "com.allinoneime.inputmethod.AllInOneIME")
        #expect(plist["CFBundleIdentifier"] as? String == "com.allinoneime.inputmethod.AllInOneIME")
    }
}
