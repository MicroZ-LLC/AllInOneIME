import AllInOneIMECore
import Foundation
import Testing

@testable import AllInOneIMEMac

@Suite(.serialized)
struct MagicKeyPopoverTextRoundEightAcceptanceTests {
    static let keys = MagicKeyPopoverTextRoundSevenAcceptanceTests.texts.map { $0.english } + ["Turn off %@ for %@?"]

    @Test func theOldRecordingTextIsNoLongerLive() throws {
        #expect(try MagicKeyRoundSevenCatalog.liveEntry("Press a key combination…") == nil, "\"Press a key combination…\" is still live")
        let strings = try MagicKeyRoundSevenCatalog.strings()
        #expect(strings["Press a key combination…"] == nil, "\"Press a key combination…\" is still in the catalog, live or stale")
    }

    @Test func noLiveAppMagicKeyTextHasThreeDotsInAnyLanguage() throws {
        for key in Self.keys {
            let entry = try #require(try MagicKeyRoundSevenCatalog.liveEntry(key), "no live app catalog entry \"\(key)\"")
            let texts = [key, entry["comment"] as? String ?? ""] + MagicKeyRoundSevenCatalog.translations(entry).values
            for text in texts { #expect(!text.contains("..."), "\"\(key)\": \(text)") }
        }
    }
}

extension MagicKeyPopoverTextRoundSevenAcceptanceTests {
    @Test func noMagicKeyPopoverTextHasThreeDotsInEnglishOrChinese() {
        let saved = UIText.choice
        defer { UIText.choice = saved }
        for choice in ["en", "zh"] {
            UIText.choice = choice
            let texts = MagicKeyPopoverTextRoundSevenAcceptanceTests.texts.map { $0.text() }
                + [MagicKeyPopoverText.pressRecording, MagicKeyPopoverText.footer, MagicKeyPopoverText.fieldHint]
            for text in texts { #expect(!text.contains("..."), "\(choice): \(text)") }
        }
    }
}
