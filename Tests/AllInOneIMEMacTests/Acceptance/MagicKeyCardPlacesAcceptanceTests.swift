import Foundation
import Testing

@testable import AllInOneIMEMac

@Suite(.serialized)
struct MagicKeyCardPlacesAcceptanceTests {
    struct Card: Sendable, CustomTestStringConvertible {
        var state: String
        var language: String
        var width: Int

        var name: String { "\(language).\(state).\(width)" }
        var testDescription: String { "\(state), \(language), \(width) points" }
    }

    struct Places {
        var row: NSRect
        var key: NSRect
        var drawn: CGFloat
        var block: CGFloat
        var change: NSRect
        var words: NSRect?
        var lines: [NSRect]
        var below: [NSRect]
        var needs: CGFloat?

        var text: NSRect { lines.dropFirst().reduce(lines[0]) { $0.union($1) } }
    }

    static let cards = ["character", "optionF5", "optionSpace", "taken"].flatMap { state in
        ["en", "zh"].flatMap { language in [620, 720].map { Card(state: state, language: language, width: $0) } }
    }

    static func places(_ card: Card) throws -> Places {
        let told = try MagicKeyOnlyOneChild.places.get()
        func part(_ name: String) throws -> String { try #require(told["\(card.name).\(name)"], "\(card.name): no \(name)") }
        func number(_ name: String) throws -> CGFloat {
            let value = try part(name)
            return CGFloat(try #require(Double(value), "\(card.name): \(name) is \(value)"))
        }
        func lines(_ name: String) throws -> [NSRect] {
            let lines = try part(name)
            return lines == "none" ? [] : lines.components(separatedBy: "|").map(NSRectFromString)
        }
        let beside = try lines("lines")
        try #require(!beside.isEmpty, "\(card.name): nothing is drawn beside the key")
        return Places(row: NSRectFromString(try part("row")), key: NSRectFromString(try part("key")), drawn: try number("drawn"),
                      block: try number("block"),
                      change: NSRectFromString(try part("change")), words: told["\(card.name).words"].map(NSRectFromString), lines: beside,
                      below: try lines("below"), needs: card.state == "taken" ? try number("needs") : nil)
    }

    @Test(arguments: cards)
    func theBigKeyIsAsFarFromTheBlocksLeftEdgeAsChangeIsFromItsRight(_ card: Card) throws {
        let places = try Self.places(card), left = places.key.minX - places.row.minX, right = places.row.maxX - places.change.maxX
        #expect(left >= 12 && abs(left - right) <= 0.5, "the key is \(left) from the block's left edge, Change \(right) from its right")
        #expect(abs(places.drawn - places.key.minX) <= 1, "the key's face is drawn from \(places.drawn), it begins at \(places.key.minX)")
    }

    @Test(arguments: cards)
    func theBigKeyKeepsItsFullSizeBesideTheText(_ card: Card) throws {
        let places = try Self.places(card), height = MagicKeyLayout.cardKeyHeight, gap = height * 8 / 52
        let second = card.state == "character" ? 0 : gap + MagicKeyLayout.keyWidth(height: height, isSpace: card.state != "optionF5")
        #expect(abs(places.key.width - (height + second)) <= 0.5 && abs(places.key.height - height) <= 0.5, "\(places.key)")
    }

    @Test(arguments: cards)
    func theBlockIsAtLeast128PointsHigh(_ card: Card) throws {
        let places = try Self.places(card)
        #expect(places.block >= 127.5, "the block is \(places.block) high")
    }

    @Test(arguments: cards)
    func theWarningStandsBelowTheKeyAndTheNameAndBeginsWhereTheKeyDoes(_ card: Card) throws {
        let places = try Self.places(card)
        #expect((places.words != nil) == (card.state == "taken"), "a line stands under the key: \(String(describing: places.words))")
        #expect(places.lines.count == 1, "more than the name, the help button and Change beside the key: \(places.lines)")
        guard let words = places.words else { return }
        #expect(words.maxY <= places.key.minY + 0.5, "the warning begins at \(words.maxY), the key ends at \(places.key.minY)")
        #expect(words.maxY <= places.text.minY + 0.5, "the warning begins at \(words.maxY), the name ends at \(places.text.minY)")
        for line in places.below {
            #expect(abs(line.minX - places.key.minX) <= 4, "a line begins at \(line.minX), the key at \(places.key.minX): \(places.below)")
            #expect(line.maxX <= places.change.maxX + 0.5, "a line ends at \(line.maxX), Change at \(places.change.maxX): \(places.below)")
        }
    }

    @Test(arguments: cards)
    func theNameIsCentredOnTheBigKey(_ card: Card) throws {
        let places = try Self.places(card)
        #expect(abs(places.text.midY - places.key.midY) <= 3, "the text's middle is \(places.text.midY), the key's \(places.key.midY): \(places.lines)")
    }

    @Test(arguments: cards)
    func sixteenPointsOrMoreStayBetweenTheBigKeyAndTheText(_ card: Card) throws {
        let places = try Self.places(card)
        #expect(places.text.minX - places.key.maxX >= 15.5, "the text begins at \(places.text.minX), the key ends at \(places.key.maxX)")
    }

    @Test(arguments: cards)
    func theWarningIsOneWholeLineAndNothingElseStandsBelow(_ card: Card) throws {
        let places = try Self.places(card), below = places.below
        guard let needs = places.needs else {
            #expect(below.isEmpty, "something stands below the key: \(below)")
            return
        }
        #expect(below.count == 1, "\(below)")
        let shown = below.map(\.width).reduce(0, +) - 20
        #expect(shown >= needs - 12, "the text needs \(needs) points and has \(shown): \(below)")
    }
}
