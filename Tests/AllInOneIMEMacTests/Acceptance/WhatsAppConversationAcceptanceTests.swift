import AllInOneIMECore
import CoreGraphics
import Foundation
import Testing

struct WhatsAppConversationAcceptanceTests {
    typealias W = WhatsAppWindow

    static let long = String(String(repeating: "word by word ", count: 80).prefix(929)) + "."

    static let measured = W(rows: [
        W.theirs("Are you at home").wide(210), W.mine("Not yet").wide(120), W.day("Mon, Dec. 21"), W.theirs("Yes").wide(64),
        W.mine(long).wide(562), W.theirs("Is the room free at noon now").wide(330), W.mine("It is").wide(84),
    ])

    @Test(arguments: ["AXHeading", "AXStaticText"])
    func m5_everyMessageOfTheMeasuredChatIsARowUnderItsSide(headings: String) throws {
        var window = Self.measured
        window.headings = headings
        let read = try window.reply()
        #expect(read.messages == [
            "them: \u{200E}message, Are you at home, March 23, at 10:36\u{202F}PM, \u{200E}Received from Anna Brown",
            "me: \u{200E}Your message, Not yet, March 23, at 10:36\u{202F}PM, \u{200E}Sent to Anna Brown, \u{200E}Red",
            "Mon, Dec. 21",
            "them: \u{200E}message, Yes, March 23, at 10:36\u{202F}PM, \u{200E}Received from Anna Brown",
            "me: \u{200E}Your message, \(Self.long), March 23, at 10:36\u{202F}PM, \u{200E}Sent to Anna Brown, \u{200E}Red",
            "them: \u{200E}message, Is the room free at noon now, March 23, at 10:36\u{202F}PM, \u{200E}Received from Anna Brown",
            "me: \u{200E}Your message, It is, March 23, at 10:36\u{202F}PM, \u{200E}Sent to Anna Brown, \u{200E}Red",
        ])
        #expect(read.latestIsYours)
    }

    @Test(arguments: [1000, 1470, 2560] as [CGFloat], [320, 606] as [CGFloat])
    func m5_theSideIsRightAtAnyWindowWidth(width: CGFloat, chats: CGFloat) throws {
        for share in [0.1, 0.35, 0.65] as [CGFloat] {
            let bubble = (width - chats) * share
            let rows = [W.theirs("Shall we go"), W.mine("Yes please"), W.day("Mon, Dec. 21"), W.theirs("Good")].map { $0.wide(bubble) }
            let window = W(window: CGRect(x: 0, y: 34, width: width, height: 922), chats: chats, rows: rows)
            let read = try window.reply()
            #expect(read.messages == rows.lines, "bubbles \(bubble) wide in a pane of \(width - chats)")
            #expect(!read.latestIsYours, "\(read.messages)")
        }
    }

    @Test(arguments: [true, false])
    func m5_aChatOfOneSideHasNoLabels(mine: Bool) throws {
        let rows = ["Good morning", "Are you there", "I will wait here"].map { mine ? W.mine($0) : W.theirs($0) }
        #expect(try W(rows: rows).reply().messages == rows.map(\.told))
        let dated = [W.day("Mon, Dec. 21")] + rows
        #expect(try W(rows: dated).reply().messages == dated.map(\.told))
    }

    @Test func m3_nothingOfTheChatListGoesInAndTheNameIsFound() throws {
        let read = try Self.measured.reply()
        #expect(read.name == "Anna Brown")
        #expect(read.messages.allSatisfy { line in W.chatTexts.allSatisfy { !line.contains($0) } }, "\(read.messages)")
        let element = W(rows: []).element
        #expect(ChatRead(try element.reply(in: W.app))?.messages ?? [] == [])
        #expect(try element.typing(in: W.app).messages ?? "" == "")
    }

    @Test func m3_theTypingLanguageGetsTheChatAndNothingBesideIt() throws {
        let rows = [W.theirs("Yes"), W.mine("It is"), W.day("Mon, Dec. 21"), W.theirs("Good")]
        let typing = try W(rows: rows).element.typing(in: W.app)
        #expect(typing.name == "Anna Brown")
        #expect(typing.messages == "Yes\nMarch 23\nIt is\nMarch 23\nGood\nMarch 23")
    }
}
