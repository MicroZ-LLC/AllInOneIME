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
        var plate: CGFloat
        var change: NSRect
        var words: NSRect?
        var lines: [NSRect]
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
        let lines = try part("lines").components(separatedBy: "|").map(NSRectFromString)
        return Places(row: NSRectFromString(try part("row")), key: NSRectFromString(try part("key")), plate: try number("plate"),
                      change: NSRectFromString(try part("change")), words: told["\(card.name).words"].map(NSRectFromString), lines: lines,
                      needs: card.state == "taken" ? try number("needs") : nil)
    }

    @Test(arguments: cards)
    func theBigKeyIsAsFarFromTheBlocksLeftEdgeAsChangeIsFromItsRight(_ card: Card) throws {
        let places = try Self.places(card), left = places.key.minX - places.row.minX, right = places.row.maxX - places.change.maxX
        #expect(left >= 12 && abs(left - right) <= 0.5, "the key is \(left) from the block's left edge, Change \(right) from its right")
        #expect(abs(places.plate - places.key.minX) <= 1, "the key is drawn from \(places.plate), it begins at \(places.key.minX)")
    }

    @Test(arguments: cards)
    func theBigKeyKeepsItsFullSizeBesideTheText(_ card: Card) throws {
        let places = try Self.places(card), height = MagicKeyLayout.cardKeyHeight, gap = height * 8 / 52
        let second = card.state == "character" ? 0 : gap + MagicKeyLayout.keyWidth(height: height, isSpace: card.state != "optionF5")
        #expect(abs(places.key.width - (2 * 7 + height + second)) <= 0.5 && abs(places.key.height - (2 * 7 + height)) <= 0.5, "\(places.key)")
    }

    @Test(arguments: cards)
    func theWarningBeginsUnderTheNameAndEndsBeforeChangeDoes(_ card: Card) throws {
        let places = try Self.places(card), first = try #require(places.lines.first)
        #expect((places.words != nil) == (card.state == "taken"), "a line stands under the name: \(String(describing: places.words))")
        for line in places.lines.dropFirst() {
            #expect(line.maxX <= places.change.maxX + 0.5, "a line ends at \(line.maxX), Change at \(places.change.maxX): \(places.lines)")
        }
        guard places.lines.count > 1 else { return }
        #expect(abs(places.lines[1].minX - first.minX) <= 4, "the warning begins at \(places.lines[1].minX), the name at \(first.minX)")
    }

    @Test(arguments: cards)
    func theTextIsCentredOnTheBigKey(_ card: Card) throws {
        let places = try Self.places(card)
        #expect(abs(places.text.midY - places.key.midY) <= 3, "the text's middle is \(places.text.midY), the key's \(places.key.midY): \(places.lines)")
    }

    @Test(arguments: cards)
    func sixteenPointsOrMoreStayBetweenTheBigKeyAndTheText(_ card: Card) throws {
        let places = try Self.places(card)
        #expect(places.text.minX - places.key.maxX >= 15.5, "the text begins at \(places.text.minX), the key ends at \(places.key.maxX)")
    }

    @Test(arguments: cards)
    func theTextIsWholeAndALongLineGoesOnBelow(_ card: Card) throws {
        let places = try Self.places(card), below = places.lines.dropFirst()
        guard let needs = places.needs else {
            #expect(below.isEmpty, "more than the name, the help button and Change: \(places.lines)")
            return
        }
        #expect((1...2).contains(below.count), "\(places.lines)")
        let shown = below.map(\.width).reduce(0, +) - 20
        #expect(shown >= needs - 12, "the text needs \(needs) points and has \(shown): \(places.lines)")
    }
}
