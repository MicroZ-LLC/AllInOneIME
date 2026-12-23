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
        var words: NSRect
        var lines: [NSRect]
        var needs: CGFloat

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
                      change: NSRectFromString(try part("change")), words: NSRectFromString(try part("words")), lines: lines, needs: try number("needs"))
    }

    @Test(arguments: cards)
    func theBigKeyBeginsAtTheLeftEdgeOfTheRow(_ card: Card) throws {
        let places = try Self.places(card), edge = places.row.minX
        #expect(abs(places.key.minX - edge) <= 0.5, "the key begins at \(places.key.minX), the row at \(edge)")
        #expect(abs(places.plate - edge) <= 1, "the key is drawn from \(places.plate), the row begins at \(edge)")
    }

    @Test(arguments: cards)
    func theBigKeyKeepsItsFullSizeBesideTheText(_ card: Card) throws {
        let places = try Self.places(card), height = MagicKeyLayout.cardKeyHeight, gap = height * 8 / 52
        let second = card.state == "character" ? 0 : gap + MagicKeyLayout.keyWidth(height: height, isSpace: card.state != "optionF5")
        #expect(abs(places.key.width - (2 * 7 + height + second)) <= 0.5 && abs(places.key.height - (2 * 7 + height)) <= 0.5, "\(places.key)")
    }

    @Test(arguments: cards)
    func everyLineOfTheTextEndsAtTheRightEdgeOfTheRow(_ card: Card) throws {
        let places = try Self.places(card), edge = places.row.maxX
        #expect(abs(places.change.maxX - edge) <= 0.5, "Change ends at \(places.change.maxX), the row at \(edge)")
        #expect(abs(places.words.maxX - edge) <= 0.5, "the text below ends at \(places.words.maxX), the row at \(edge)")
        for line in places.lines { #expect((-0.5...4).contains(edge - line.maxX), "a line ends at \(line.maxX), the row at \(edge): \(places.lines)") }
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
        let places = try Self.places(card), below = places.lines.dropFirst(), taken = card.state == "taken", wraps = taken && card.width == 620
        #expect(places.lines.count == (card.state == "character" || taken && !wraps ? 2 : 3), "\(places.lines)")
        let first = try #require(below.first)
        let shown = taken ? below.map(\.width).reduce(0, +) - 20 : first.width
        #expect(shown >= places.needs - 12, "the text needs \(places.needs) points and has \(shown): \(places.lines)")
    }
}
