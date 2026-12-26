import AllInOneIMECore
import CoreGraphics
import Foundation
import Testing

struct MessagesConversationAcceptanceTests {
    typealias W = MessagesWindow

    static let silenced = W.note("Anna Brown has notifications silenced")

    static let measured = W(rows: [
        W.theirs("Yes").wide(63), W.mine("Thank you").wide(76), W.mine("Can we meet today").wide(190), W.theirs("Sure").wide(70),
        W.note("Yesterday, 9:41 AM"), W.theirs("Good morning").wide(130), W.mine("Morning to you").wide(150),
        W.theirs("Is the room free at noon now").wide(386), W.mine("Let me look").wide(120), W.mine("It is").wide(66),
        W.theirs("Great").wide(72), W.theirs("See you there").wide(140), W.note("Today, 3:33 PM"), W.link(W.mine("example.com/ab")),
        W.receipt("Read 3:33 PM"), silenced,
    ])

    @Test func m1_everyMessageOfTheMeasuredChatIsARowUnderItsSide() throws {
        #expect(try Self.measured.reply().messages == [
            "them: Anna Brown, Yes, 3:33 PM",
            "me: Your iMessage, Thank you, 3:33 PM",
            "me: Your iMessage, Can we meet today, 3:33 PM",
            "them: Anna Brown, Sure, 3:33 PM",
            "Yesterday, 9:41 AM",
            "them: Anna Brown, Good morning, 3:33 PM",
            "me: Your iMessage, Morning to you, 3:33 PM",
            "them: Anna Brown, Is the room free at noon now, 3:33 PM",
            "me: Your iMessage, Let me look, 3:33 PM",
            "me: Your iMessage, It is, 3:33 PM",
            "them: Anna Brown, Great, 3:33 PM",
            "them: Anna Brown, See you there, 3:33 PM",
            "Today, 3:33 PM",
            "me: Your iMessage, example.com/ab, 3:33 PM",
        ])
    }

    @Test(arguments: [660, 800, 1024, 1470, 2560] as [CGFloat], [0, 90, 320, 420] as [CGFloat])
    func m1_theSideIsRightAtAnyWindowWidthWithOrWithoutTheSidebar(width: CGFloat, sidebar: CGFloat) throws {
        for share in [0.1, 0.35, 0.65] as [CGFloat] {
            let bubble = (width - sidebar) * share
            let rows = [W.theirs("Shall we go"), W.mine("Yes please"), W.link(W.theirs("example.com/ab")), W.mine("See you")].map { $0.wide(bubble) }
            let window = W(window: CGRect(x: 233, y: 78, width: width, height: 768), sidebar: sidebar, rows: rows)
            let read = try window.reply()
            #expect(read.messages == rows.lines, "bubbles \(bubble) wide in a pane of \(width - sidebar)")
        }
    }

    @Test func m1_aShortAndALongBubbleOfOneSideHaveTheSameSide() throws {
        let rows = [W.theirs("Yes").wide(40), W.theirs("A long one of theirs").wide(455), W.mine("No").wide(40), W.mine("A long one of mine").wide(455)]
        #expect(try W(rows: rows).reply().messages == rows.lines)
    }

    @Test func m1_equalMessagesStayRowsOfTheirOwn() throws {
        let rows = [W.theirs("Yes"), W.mine("Yes"), W.theirs("Yes"), W.theirs("Yes"), W.mine("Yes"), W.mine("Yes")]
        #expect(try W(rows: rows).reply().messages == rows.lines)
    }

    @Test func m1_aMessageOfSeveralLinesIsOneWholeRow() throws {
        let rows = [W.theirs("Good morning"), W.mine("First line\nSecond line\n\nLast line"), W.theirs("Thank you")]
        let read = try W(rows: rows).reply()
        #expect(read.messages.count == 3, "\(read.messages)")
        let words = read.messages.dropFirst().first?.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(words == "me: Your iMessage, First line Second line Last line, 3:33 PM")
        #expect(read.messages.allSatisfy { !$0.contains("\n") }, "\(read.messages)")
    }

    @Test(arguments: [true, false])
    func m1_aVeryLongMessageIsWhole(mine: Bool) throws {
        let words = (1...380).map { "word\($0)" }.joined(separator: " ")
        let rows = [W.theirs("Good morning"), W.mine("Good morning to you"), (mine ? W.mine(words) : W.theirs(words)).wide(455), W.theirs("Thank you")]
        #expect(try W(rows: rows).reply().messages == rows.lines)
    }

    @Test func m1_aMessageThatReadsLikeANoteKeepsItsSide() throws {
        let rows = [W.theirs("Today, 3:33 PM"), W.mine("Read 3:33 PM"), W.theirs("Delivered"), W.mine("Delivered")]
        let read = try W(rows: rows).reply()
        #expect(read.messages == rows.lines)
        #expect(read.latestIsYours, "\(read.messages)")
    }

    @Test(arguments: [true, false])
    func m1_aChatOfOneSideHasNoLabels(mine: Bool) throws {
        let rows = ["Good morning", "Are you there", "I will wait here"].map { mine ? W.mine($0) : W.theirs($0) }
        #expect(try W(rows: rows).reply().messages == rows.map(\.told))
    }

    @Test func m2_notesBetweenMessagesStayInTheirPlaceWithoutASide() throws {
        let rows = [
            W.note("Monday, 9:41 AM"), W.theirs("Good morning"), W.mine("Good morning to you"), W.receipt("Delivered"), W.note("Today, 3:33 PM"),
            W.theirs("Is it open"), W.mine("It is"), W.receipt("Read 3:33 PM"), Self.silenced, W.theirs("Thank you"),
        ]
        #expect(try W(rows: rows).reply().messages == [
            "Monday, 9:41 AM", "them: Anna Brown, Good morning, 3:33 PM", "me: Your iMessage, Good morning to you, 3:33 PM", "Delivered",
            "Today, 3:33 PM", "them: Anna Brown, Is it open, 3:33 PM", "me: Your iMessage, It is, 3:33 PM", "Read 3:33 PM",
            "Anna Brown has notifications silenced", "them: Anna Brown, Thank you, 3:33 PM",
        ])
    }

    static let endings = [
        [], [W.receipt("Delivered")], [W.receipt("Read 3:33 PM")], [silenced], [W.receipt("Delivered"), silenced], [W.receipt("Read 3:33 PM"), silenced],
    ]

    @Test(arguments: endings.indices)
    func m2b_theLastRowIsTheNewestMessageWhateverNotesStandBelowIt(ending: Int) throws {
        for newest in [W.mine("See you then"), W.theirs("See you then"), W.link(W.mine("example.com/ab")), W.link(W.theirs("example.com/ab"))] {
            let rows = [W.theirs("Good morning"), W.mine("Good morning to you"), W.note("Today, 3:33 PM"), W.theirs("Shall we meet"), newest]
            let read = try W(rows: rows + Self.endings[ending]).reply()
            #expect(read.messages == rows.lines)
            #expect(read.latestIsYours == (newest.side == "me"), "whose is the newest: \(read.messages)")
        }
    }

    static let notes = [W.note("Monday, 9:41 AM"), W.receipt("Delivered"), W.note("Today, 3:33 PM"), W.receipt("Read 3:33 PM"), silenced]

    @Test(arguments: [0, 320] as [CGFloat], [1, 3, 5])
    func m2b_aChatOfNotesAloneIsNoConversation(sidebar: CGFloat, count: Int) throws {
        let source = try W(sidebar: sidebar, rows: Array(Self.notes.prefix(count))).element.reply(in: W.app)
        #expect(source == nil)
    }

    @Test func m3_anEmptyChatTakesNothingFromTheSidebar() throws {
        let element = W(rows: []).element
        #expect(ChatRead(try element.reply(in: W.app))?.messages ?? [] == [])
        #expect(try element.typing(in: W.app).messages ?? "" == "")
    }

    static func table(_ role: String, _ frame: CGRect) -> ChatElement {
        ChatElement.list(role, frame, ["Kim: a row of a table", "Lea: a second row", "Max: a third row", "Noa: a fourth row"].enumerated().map { index, text in
            (text, CGRect(x: frame.minX + 10, y: frame.minY + CGFloat(index) * 30, width: 200, height: 24))
        })
    }

    @Test(arguments: ["AXTable", "AXList", "AXOutline"])
    func m3_nothingOfAnotherListGoesIn(role: String) throws {
        var window = Self.measured
        window.beside = [Self.table(role, CGRect(x: 233, y: 78, width: 320, height: 300))]
        window.above = [Self.table(role, CGRect(x: 553, y: 78, width: 704, height: 130))]
        #expect(try window.reply().messages == Self.measured.reply().messages)
        #expect(try window.typingWords() == Self.measured.typingWords())
    }

    @Test(arguments: ["AXTable", "AXList", "AXOutline"])
    func m3_aChatOfNotesAloneTakesNothingFromAnotherList(role: String) throws {
        let list = Self.table(role, CGRect(x: 233, y: 78, width: 320, height: 300))
        let element = W(sidebar: 0, rows: Self.notes, beside: [list]).element
        #expect(try element.reply(in: W.app) == nil)
        #expect(try element.typing(in: W.app).messages ?? "" == "")
    }

    @Test(arguments: [0, 90, 320] as [CGFloat])
    func m3_theNameOfTheChatIsFound(sidebar: CGFloat) throws {
        for rows in [Self.measured.rows, [W.theirs("Good morning"), W.mine("Good morning to you"), W.theirs("Thank you")]] {
            let window = W(sidebar: sidebar, rows: rows)
            #expect(try window.reply().name == "Anna Brown, Ben Carter E.")
            #expect(try window.element.typing(in: W.app).name == "Anna Brown, Ben Carter E.")
        }
    }

    @Test func m7_aConversationLongerThanAReadGivesItsNewestMessagesWhole() throws {
        let rows = (1...120).map { index in
            let words = "This is message number \(index) of a chat with a great many messages in it"
            return index % 2 == 0 ? W.mine(words) : W.theirs(words)
        }
        let read = try W(rows: rows).reply()
        #expect(read.messages == rows.lines.suffix(read.messages.count))
        #expect(read.messages.count < rows.count, "premise: the conversation fits into one read")
        #expect(read.messages.joined(separator: "\n").count >= ReplyContext.Limits.message)
    }
}
