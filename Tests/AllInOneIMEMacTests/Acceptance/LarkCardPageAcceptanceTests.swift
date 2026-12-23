import CoreGraphics
import Testing

struct LarkCardPage: CustomTestStringConvertible, Sendable {
    enum Layout: String, CaseIterable, Sendable {
        case theReplyBoxHasItsOwnFrame, thePartsOfTheReplyBoxAreInTheCard, everyPartIsInTheCard
    }

    static let other = ["Card A: the budget of the spring", "Card A: who signs it", "Card A: by Friday"]
    static let own = ["Card B: lunch at noon", "Card B: at the noodle shop", "Card B: bring Eli", "Card B: see you there"]
    static let reply = LarkQuotedBox("no quote, one line typed")

    let layout: Layout
    let message: CGFloat
    let gap: CGFloat
    var testDescription: String { "\(layout.rawValue), a message \(message) points high, \(gap) points between the cards" }

    var messages: [String] { Array(Self.own.prefix(Int(message / 28))) }

    var cards: (other: CGRect, own: CGRect) {
        let frame = Self.reply.toolbar, top = frame.minY - message
        return (CGRect(x: frame.minX, y: top - gap - 200, width: frame.width, height: 200),
                CGRect(x: frame.minX, y: top, width: frame.width, height: message + frame.height))
    }

    func page() -> [LarkNode] {
        let (other, own) = cards
        let column = CGRect(x: LarkReal.column.minX, y: other.minY, width: LarkReal.column.width, height: LarkReal.column.maxY - other.minY)
        var nodes = [LarkConversation.group(at: 11, frame: LarkReal.web), LarkConversation.group(at: 12, frame: column)]
        nodes += [LarkConversation.group(at: 13, frame: other)] + Self.part(Self.other, at: 14, in: other)
        nodes.append(LarkConversation.group(at: 13, frame: own))
        let part = Self.part(messages, at: 14, in: CGRect(x: own.minX, y: own.minY, width: own.width, height: message))
        nodes += layout == .everyPartIsInTheCard ? LarkConversation.shifted(Array(part.dropFirst()), by: -1) : part
        let reply = Self.reply.aroundTheBox(at: 14)
        return nodes + (layout == .theReplyBoxHasItsOwnFrame ? reply : LarkConversation.shifted(Array(reply.dropFirst()), by: -1))
    }

    private static func part(_ texts: [String], at depth: Int, in card: CGRect) -> [LarkNode] {
        [LarkConversation.group(at: depth, frame: card.insetBy(dx: 13, dy: 0))] + texts.enumerated().map { index, text -> LarkNode in
            let line = CGRect(x: card.minX + 26, y: card.minY + 4 + 28 * CGFloat(index), width: 400, height: 20)
            return LarkConversation.text(text, at: depth + 1, frame: line)
        }
    }
}

struct LarkCardPageAcceptanceTests {
    static let messages: [CGFloat] = [60, 96, 120, 121]
    static let gaps: [CGFloat] = [0, 12]

    static func expectItsOwnMessageOrNothing(_ card: LarkCardPage) {
        let outcome = LarkPane.outcome(card.page())
        let foreign = LarkPane.taken(outcome.lines, from: LarkCardPage.other)
        #expect(foreign.isEmpty, "\(card): the text of the card above was read as the conversation: \(foreign)")
        #expect(outcome.lines.isEmpty || outcome.lines == card.messages, "\(card): the read gave \(outcome.lines)")
    }

    @Test(arguments: messages, gaps)
    func aReplyBoxBelowAShortMessageNeverGetsTheTextOfTheCardAbove(message: CGFloat, gap: CGFloat) {
        let long = LarkCardPage(layout: .theReplyBoxHasItsOwnFrame, message: 300, gap: gap)
        LarkPane.expectTranscript(LarkPane.outcome(long.page()), "control: \(long)", long.messages)
        Self.expectItsOwnMessageOrNothing(LarkCardPage(layout: .theReplyBoxHasItsOwnFrame, message: message, gap: gap))
    }

    @Test(arguments: messages, gaps)
    func aReplyBoxWhosePartsAreDirectlyInTheCardNeverGetsTheTextOfTheCardAbove(message: CGFloat, gap: CGFloat) {
        for layout in [LarkCardPage.Layout.thePartsOfTheReplyBoxAreInTheCard, .everyPartIsInTheCard] {
            Self.expectItsOwnMessageOrNothing(LarkCardPage(layout: layout, message: message, gap: gap))
        }
    }
}
