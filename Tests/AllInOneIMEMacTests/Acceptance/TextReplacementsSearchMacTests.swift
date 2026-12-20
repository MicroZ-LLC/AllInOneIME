import AllInOneIMECore
import Foundation
import Testing

@Suite(.serialized)
struct TextReplacementsSearchMacTests {
    typealias Ask = Settings120Child.Ask
    typealias Found = Settings120Child.Found

    static let row = Found("textReplacements", "inputAndKeys")

    static let ownName: [(interface: String, query: String)] = [("zh", "文本替换"), ("en", "Text Replacements")]
    static let otherWays: [(interface: String, query: String)] = [
        ("en", "text replacements"), ("en", "replacements"), ("zh", "替换"),
        ("zh", "Text Replacements"), ("en", "文本替换"),
    ]

    @Test func theSwitchsNameFindsItsOwnRowFirst() throws {
        let asks = Self.ownName.map { Ask(.fresh, $0.interface, $0.query) }
        let report = try Settings120Child.run(asks)
        for ask in asks {
            let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
            #expect(found.first == Self.row, "\(ask): the switch's row isn't first: \(found)")
        }
    }

    @Test func itsWordsFindItsRow() throws {
        let asks = Self.otherWays.map { Ask(.fresh, $0.interface, $0.query) }
        let report = try Settings120Child.run(asks)
        for ask in asks {
            let found = try #require(report.found(ask), "\(ask) not searched: \(report)")
            #expect(found.contains(Self.row), "\(ask): the switch's row isn't found: \(found)")
        }
    }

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
