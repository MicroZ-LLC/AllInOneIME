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
    var inRows = false
    var tellsTheMessagesFrame = true

    var testDescription: String {
        let row = inRows ? ", each card in a row as wide as the page" : "", frame = tellsTheMessagesFrame ? "" : ", no frame told for the message"
        return "\(layout.rawValue), a message \(message) points high, \(gap) points between the cards\(row)\(frame)"
    }

    var messages: [String] { Array(Self.own.prefix(Int(message / 28))) }

    var cards: (other: CGRect, own: CGRect) {
        let frame = Self.reply.toolbar, top = frame.minY - message
        return (CGRect(x: frame.minX, y: top - gap - 200, width: frame.width, height: 200),
                CGRect(x: frame.minX, y: top, width: frame.width, height: message + frame.height))
    }

    func page() -> [LarkNode] {
        let (other, own) = cards
        let column = CGRect(x: LarkReal.column.minX, y: other.minY, width: LarkReal.column.width, height: LarkReal.column.maxY - other.minY)
        var part = Self.part(messages, at: 14, in: CGRect(x: own.minX, y: own.minY, width: own.width, height: message))
        if !tellsTheMessagesFrame { for index in part.indices { part[index].frame = nil } }
        let reply = Self.reply.aroundTheBox(at: 14)
        let card = [LarkConversation.group(at: 13, frame: own)]
            + (layout == .everyPartIsInTheCard ? LarkConversation.shifted(Array(part.dropFirst()), by: -1) : part)
            + (layout == .theReplyBoxHasItsOwnFrame ? reply : LarkConversation.shifted(Array(reply.dropFirst()), by: -1))
        let above = [LarkConversation.group(at: 13, frame: other)] + Self.part(Self.other, at: 14, in: other)
        return [LarkConversation.group(at: 11, frame: LarkReal.web), LarkConversation.group(at: 12, frame: column)]
            + placed(above, from: other.minY, to: own.minY) + placed(card, from: own.minY, to: own.maxY)
    }

    private func placed(_ card: [LarkNode], from top: CGFloat, to bottom: CGFloat) -> [LarkNode] {
        guard inRows else { return card }
        let row = CGRect(x: LarkReal.column.minX, y: top, width: LarkReal.column.width, height: bottom - top)
        return [LarkConversation.group(at: 13, frame: row)] + LarkConversation.shifted(card, by: 1)
    }

    private static func part(_ texts: [String], at depth: Int, in card: CGRect) -> [LarkNode] {
        [LarkConversation.group(at: depth, frame: card.insetBy(dx: 13, dy: 0))] + texts.enumerated().map { index, text -> LarkNode in
            let line = CGRect(x: card.minX + 26, y: card.minY + 4 + 28 * CGFloat(index), width: 400, height: 16)
            return LarkConversation.text(text, at: depth + 1, frame: line)
        }
    }
}

struct LarkCardPageAcceptanceTests {
    typealias Quotes = LarkQuoteInTheBoxAcceptanceTests

    static let messages: [CGFloat] = [40, 60, 96, 120, 121]
    static let gaps: [CGFloat] = [0, 12]
    static let quotes = [Quotes.quoted, Quotes.quotedWithThreeLinesTyped, Quotes.quotedWithFiveLinesTyped]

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

    @Test(arguments: messages, gaps)
    func aCardInARowAsWideAsThePageNeverGetsTheTextOfTheCardAbove(message: CGFloat, gap: CGFloat) {
        let long = LarkCardPage(layout: .theReplyBoxHasItsOwnFrame, message: 300, gap: gap, inRows: true)
        LarkPane.expectTranscript(LarkPane.outcome(long.page()), "control: \(long)", long.messages)
        for layout in LarkCardPage.Layout.allCases {
            Self.expectItsOwnMessageOrNothing(LarkCardPage(layout: layout, message: message, gap: gap, inRows: true))
        }
    }

    @Test(arguments: messages)
    func aCardWhoseMessageDoesNotTellItsFrameNeverGetsTheTextOfTheCardAbove(message: CGFloat) {
        for layout in LarkCardPage.Layout.allCases {
            Self.expectItsOwnMessageOrNothing(LarkCardPage(layout: layout, message: message, gap: 0, tellsTheMessagesFrame: false))
        }
    }

    @Test(arguments: quotes)
    func theRealChatIsStillReadWithAQuoteInTheBox(shape: LarkQuotedBox) throws {
        Quotes.expectConversation(try Quotes.outcome(shape), "control: \(shape.testDescription)")
    }

    struct Reach: CustomTestStringConvertible, Sendable {
        let left: CGFloat
        let right: CGFloat
        let isEnough: Bool
        var testDescription: String { "a list \(left) points wider on the left, \(right) on the right" }
    }

    static let reaches = [
        Reach(left: 20, right: 20, isEnough: true), Reach(left: 2, right: 2, isEnough: true), Reach(left: 1, right: 20, isEnough: false),
        Reach(left: 20, right: 1, isEnough: false), Reach(left: 0, right: 0, isEnough: false),
    ]

    static let smallestPart = LarkQuotedBox("a part 14 points high above the box", quote: .image(14))

    @Test(arguments: quotes + [smallestPart], reaches)
    func pastAPartAboveTheBoxOnlyAListWiderThanTheirFrameOnBothSidesIsRead(shape: LarkQuotedBox, reach: Reach) throws {
        let frame = shape.toolbar
        let list = CGRect(x: frame.minX - reach.left, y: shape.list.minY, width: frame.width + reach.left + reach.right, height: shape.list.height)
        let outcome = try Quotes.outcome(shape) { $0.listFrame = list }
        let reason = "\(shape.testDescription), \(reach.testDescription)"
        if reach.isEnough {
            Quotes.expectConversation(outcome, reason)
        } else {
            LarkPane.expectNothing(outcome, reason, because: LarkReason.noList)
        }
    }
}
