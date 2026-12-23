import AllInOneIMECore
import CoreGraphics
import Foundation
import Testing

struct WhatsAppNotesAcceptanceTests {
    typealias W = WhatsAppWindow

    static let encrypted = W.note("Messages and calls are end-to-end encrypted")
    static let created = W.note("Ben created this group", as: "AXStaticText").wide(190)
    static let left = W.note("Ben left", as: "AXStaticText").wide(80)
    static let notes = [encrypted, W.day("Sun, Dec. 20"), created, left, W.note("消息和通话均经过端到端加密")]

    static let measured = W(rows: [
        encrypted, W.day("Sun, Dec. 20"), W.theirs("Are you at home").wide(210), W.mine("Not yet").wide(120), created,
        W.day("Mon, Dec. 21"), W.theirs("Yes").wide(64), W.mine("It is").wide(84), W.day("Tue, Dec. 22"), left,
    ])

    static let chat = [W.theirs("Good morning"), W.mine("Good morning to you"), W.day("Mon, Dec. 21"), W.theirs("Shall we meet")]

    @Test(arguments: ["AXHeading", "AXStaticText"])
    func notesHaveNoSideStayBetweenTheMessagesAndAreLeftOutBelowTheNewestOne(headings: String) throws {
        var window = Self.measured
        window.headings = headings
        let read = try window.reply()
        #expect(read.messages == [
            "Messages and calls are end-to-end encrypted",
            "Sun, Dec. 20",
            "them: \u{200E}message, Are you at home, March 23, at 10:36\u{202F}PM, \u{200E}Received from Anna Brown",
            "me: \u{200E}Your message, Not yet, March 23, at 10:36\u{202F}PM, \u{200E}Sent to Anna Brown, \u{200E}Red",
            "Ben created this group",
            "Mon, Dec. 21",
            "them: \u{200E}message, Yes, March 23, at 10:36\u{202F}PM, \u{200E}Received from Anna Brown",
            "me: \u{200E}Your message, It is, March 23, at 10:36\u{202F}PM, \u{200E}Sent to Anna Brown, \u{200E}Red",
        ])
        #expect(read.latestIsYours, "\(read.messages)")
        #expect(read.name == "Anna Brown")
    }

    @Test(arguments: notes.indices)
    func theLastRowIsTheNewestMessageWhateverNotesStandBelowIt(first: Int) throws {
        for newest in [W.mine("See you then"), W.theirs("See you then"), W.mine("See you then").wide(562), W.theirs("See you then").wide(562)] {
            for below in [Array(Self.notes[first...]), [Self.notes[first]]] {
                let rows = Self.chat + [newest], read = try W(rows: rows + below).reply()
                #expect(read.messages == rows.lines)
                #expect(read.latestIsYours == (newest.side == "me"), "whose is the newest: \(read.messages)")
            }
        }
    }

    @Test(arguments: notes.indices, ["AXHeading", "AXStaticText"])
    func aChatOfNotesAloneIsNoConversation(first: Int, headings: String) throws {
        for rows in [[Self.notes[first]], Array(Self.notes[first...]), Array(Self.notes[...first])] {
            var window = W(rows: rows)
            window.headings = headings
            #expect(try window.element.reply(in: W.app) == nil, "\(rows.lines)")
        }
    }

    static func typed(_ rows: [ChatRow]) -> String {
        String(rows.filter { $0.side != nil }.map(\.typedInWhatsApp).joined(separator: "\n").suffix(AutoLanguage.scanned))
    }

    @Test(arguments: notes.indices, ["AXHeading", "AXStaticText"])
    func aNoteTellsNothingAboutTheTypingLanguageWhereverItStands(note: Int, headings: String) throws {
        let note = Self.notes[note], short = [W.theirs("Good morning"), W.mine("Yes")]
        for rows in [[note] + short, [short[0], note, short[1]], short + [note], [note] + Self.chat + [note, note], Self.measured.rows] {
            var window = W(rows: rows)
            window.headings = headings
            #expect(try window.element.typing(in: W.app).messages == Self.typed(rows))
        }
    }

    @Test(arguments: notes.indices, ["AXHeading", "AXStaticText"])
    func aChatOfNotesAloneTellsNothingAboutTheTypingLanguage(first: Int, headings: String) throws {
        for rows in [[Self.notes[first]], Array(Self.notes[first...]), Array(Self.notes[...first])] {
            var window = W(rows: rows)
            window.headings = headings
            #expect(try window.element.typing(in: W.app).messages == nil, "\(rows.lines)")
        }
    }

    @Test(arguments: [1000, 1470, 2560] as [CGFloat], [320, 606] as [CGFloat])
    func aNoteStandsInTheMiddleAtAnyWindowWidth(width: CGFloat, chats: CGFloat) throws {
        let pane = width - chats
        for share in [0.1, 0.5, 0.63, 0.75, 0.9] as [CGFloat] {
            let note = W.note("Ben created this group").wide(pane * share)
            for newest in [W.mine("See you then"), W.theirs("See you then")] {
                let rows = [note] + Self.chat + [note, newest.wide(pane * 0.65)]
                let window = W(window: CGRect(x: 0, y: 34, width: width, height: 922), chats: chats, rows: rows + [note, W.day("Tue, Dec. 22").wide(pane)])
                #expect(try window.reply().messages == rows.lines, "a note \(pane * share) wide in a pane of \(pane)")
                #expect(try window.element.typing(in: W.app).messages == Self.typed(rows), "a note \(pane * share) wide in a pane of \(pane)")
            }
        }
    }

    @Test(arguments: [-0.03, -0.015, 0.015, 0.03] as [CGFloat])
    func onlyARowWithItsMiddleInTheOneOfTheListIsANote(share: CGFloat) throws {
        let rows = Self.chat + [W.mine("See you then")], row = Self.left.moved(864 * share)
        let read = try W(rows: rows + [row]).reply()
        #expect(read.messages == rows.lines + (abs(share) < 0.02 ? [] : [row.told]))
    }

    @Test func aMessageThatReadsLikeANoteKeepsItsSide() throws {
        let rows = [W.theirs("Ben left"), W.mine("Mon, Dec. 21"), W.theirs("Messages and calls are end-to-end encrypted").wide(542), W.mine("Ben left")]
        let read = try W(rows: rows).reply()
        #expect(read.messages == rows.lines)
        #expect(read.latestIsYours, "\(read.messages)")
    }

    @Test(arguments: [true, false])
    func notesGiveAChatOfOneSideNoLabels(mine: Bool) throws {
        let rows = [Self.encrypted] + ["Good morning", "Are you there"].map { mine ? W.mine($0) : W.theirs($0) }
        #expect(try W(rows: rows + [Self.left]).reply().messages == rows.map(\.told))
    }
}
