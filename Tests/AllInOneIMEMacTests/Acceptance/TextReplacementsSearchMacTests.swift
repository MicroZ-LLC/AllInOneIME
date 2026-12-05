import AllInOneIMECore
import Foundation
import Testing

// 0.7.7, spec "Text Replacements, round 2", item 4: "Give the Text Replacements switch its own row in Settings search if
// possible." Independent acceptance tests, written from the spec by an author other than the implementation's (whose
// changes don't edit them).
//
// Assumed contract: the switch's row is `SettingsSpot.textReplacements` (its raw value the config key it sets,
// `Config.textReplacements`, as the other rows' are), on More Settings' Input and keys group, where the switch is drawn
// (under Chinese, after the candidates removed); shown while Chinese is an input language, as the section is (the
// search lists no row the window doesn't draw: #49). Its title says what its section says: "文本替换" / "Text
// Replacements" (the words a user searches by, in either interface language, as every row's are).
// Settings120MacTests' pins (Input and keys 7, More Settings 24, 48 rows in all) changed with it.
//
// As Settings120MacTests sees the window: all of Sources/AllInOneIME compiled into a child (`Settings120Child`), which
// searches as the sidebar does (`SettingsSpot.search(typed, trigger:config:)`) with the config each test asks for, in
// each interface language. The child's home is a folder of the test's: nothing reads the user's config.

@Suite(.serialized)
struct TextReplacementsSearchMacTests {
    typealias Ask = Settings120Child.Ask
    typealias Found = Settings120Child.Found

    static let row = Found("textReplacements", "inputAndKeys")

    /// What a user types for the switch, in the interface language they read it in: its name there.
    static let ownName: [(interface: String, query: String)] = [("zh", "文本替换"), ("en", "Text Replacements")]
    /// Its name as typed otherwise: in lower case, one word of it, or in the other language (every row is found by its
    /// words in both).
    static let otherWays: [(interface: String, query: String)] = [
        ("en", "text replacements"), ("en", "replacements"), ("zh", "替换"),
        ("zh", "Text Replacements"), ("en", "文本替换"),
    ]

    /// The switch's name, in the interface's language: the search lists its row first, on Input and keys (Return on
    /// the search opens it).
    @Test func theSwitchsNameFindsItsOwnRowFirst() throws {
        let asks = Self.ownName.map { Ask(.fresh, $0.interface, $0.query) }
        let report = try Settings120Child.run(asks)
        for ask in asks {
            let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
            #expect(found.first == Self.row, "\(ask): the switch's row isn't first: \(found)")
        }
    }

    /// Typed in lower case, by one of its words, or in the other language: its row is among those found.
    @Test func itsWordsFindItsRow() throws {
        let asks = Self.otherWays.map { Ask(.fresh, $0.interface, $0.query) }
        let report = try Settings120Child.run(asks)
        for ask in asks {
            let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
            #expect(found.contains(Self.row), "\(ask): the switch's row isn't found: \(found)")
        }
    }

    /// The row lives on Input and keys only, its own title finds it there in either interface language, and it is shown
    /// while Chinese is an input language.
    @Test func itIsARowOfInputAndKeys() throws {
        let titles = Settings120MacTests.interfaces.map { Ask(.fresh, $0, "title:textReplacements") }
        let report = try Settings120Child.run([Ask(.fresh, "en", "facts"), Ask(.fresh, "en", "counts")] + titles)
        #expect(report.value("SPOT", "textReplacements") == "inputAndKeys",
                "the row is on \(report.value("SPOT", "textReplacements") ?? "no page"): \(report)")
        #expect(report.value("PLACES", "textReplacements") == "inputAndKeys", "\(report)")
        #expect(report.shown(.fresh).contains("textReplacements"), "with Chinese, the row isn't shown: \(report)")
        for ask in titles {
            let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
            #expect(found.first == Self.row, "\(ask): \(found)")
        }
    }

    /// English the only input: no Chinese, no switch drawn; the search doesn't list its row (#49's rule).
    @Test func withoutChineseItIsNeitherShownNorFound() throws {
        let asks = (Self.ownName + Self.otherWays).map { Ask(.englishOnly, $0.interface, $0.query) }
        let report = try Settings120Child.run([Ask(.englishOnly, "en", "counts")] + asks)
        #expect(!report.shown(.englishOnly).contains("textReplacements"), "\(report)")
        for ask in asks {
            let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
            #expect(!found.contains { $0.row == "textReplacements" }, "\(ask): \(found)")
        }
    }
}
