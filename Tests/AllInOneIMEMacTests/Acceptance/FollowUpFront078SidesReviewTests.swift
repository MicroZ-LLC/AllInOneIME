import AllInOneIMECore
@testable import AllInOneIMEMac
import CoreGraphics
import Foundation
import Testing

// Follow-up of the front context review, 0.7.8: the review's finding on the sides of a conversation and the owner's
// decision on it (2026-12-15), written from their text by a separate agent (AGENTS.md rule 11). The Mac's read of a
// chat's conversation (`ConversationWalk(tree:).source(above:)`) labels its messages "them: …" / "me: …" by where their
// texts lie across the list; a latest "me: " beside a "them: " makes `FrontContext.latestIsYours` true, and `@reply`
// writes a follow-up. The finding: in Slack's narrow thread pane a follow-on message's time (a link in the avatars'
// column) read as the other side's, a long message reaching the right edge as the user's, so another person's long last
// message was taken for the user's. The decision, read narrowly:
//  1. Sides are told only for a native message list of a bubble chat app (`ConversationRows.isBubbleChat`: WeChat,
//     Messages, WhatsApp, Telegram; the reader sets `walk.tellsSides` from it): never in a web page (a web area on the
//     way up: Slack, an Electron app, a browser tab, even a bubble-looking web chat), never for Slack or another app.
//  2. A link's pieces are left out of the box a row's side is judged by.
// Played on fixture trees (`FixtureTree`, the dump's shape).

struct FollowUpFront078SidesReviewTests {
    static let slack = "com.tinyspeck.slackmacgap"
    static let bubbleChats = ["com.tencent.xinWeChat", "com.apple.MobileSMS", "net.whatsapp.WhatsApp", "ru.keepcoder.Telegram"]

    /// What the walk reads above the composer of `dump`, a row a message; `app` (a bundle id): the walk told the sides
    /// as the window in front's reader tells it (`ConversationRows.isBubbleChat`), else the walk's default.
    func read(_ dump: String, app: String? = nil) throws -> (source: FrontContext.Source, messages: [String]) {
        let tree = FixtureTree(dump)
        var walk = ConversationWalk(tree: tree, characters: ReplyContext.Limits.message, elements: 6000)
        if let app { walk.tellsSides = ConversationRows.isBubbleChat(app) }
        let focused = try #require(tree.focused)
        let read = walk.source(above: focused)
        let refusal = walk.refusal
        let source = try #require(read, "nothing read: \(String(describing: refusal))")
        guard case let .conversation(_, messages, rows) = source else {
            Issue.record("not a conversation: \(source)")
            return (source, [])
        }
        #expect(rows, "not read as a list's rows: \(messages)")
        return (source, messages)
    }

    /// The side a message is labelled with: "them", "me", or "none".
    static func side(_ message: String) -> String {
        message.hasPrefix("them: ") ? "them" : message.hasPrefix("me: ") ? "me" : "none"
    }

    // MARK: Slack's narrow thread pane

    /// A thread message's row in Slack's page at `y` (its id its time): with a sender (`sender`: a button's title, then
    /// the time, a link, beside it) and a long text from x 916 to the list's right edge (1170 of 840…1180); a follow-on
    /// one's (no sender): its time a link in the avatars' column (x 845…885), its short text x 916…1036.
    static func pageMessage(_ y: Int, id: String, sender: Bool) -> String {
        let row = "          AXGroup id=message-list_\(id) (840,\(y),340,\(sender ? 120 : 40))\n"
            + "            AXGroup/AXDocument dom=c-message_kit__hover (840,\(y),340,\(sender ? 120 : 40))\n"
        guard sender else {
            return row + """
                          AXLink dom=c-link.c-timestamp (845,\(y + 8),40,16) title=T5|nl=0 desc=T5|nl=0
                            AXStaticText (845,\(y + 8),40,16) val=T5|nl=0
                          AXGroup dom=p-rich_text_section (916,\(y + 4),120,23)
                            AXStaticText (916,\(y + 4),120,23) val=T20|nl=0
            """
        }
        return row + """
                      AXButton dom=c-message__sender_button (916,\(y + 4),60,23) title=T9|nl=0
                      AXLink dom=c-link.c-timestamp (984,\(y + 8),50,18) title=T8|nl=0 desc=T8|nl=0
                        AXStaticText (984,\(y + 8),50,18) val=T8|nl=0
                      AXGroup dom=p-rich_text_section (916,\(y + 31),254,85)
                        AXStaticText (916,\(y + 31),254,85) val=T200|nl=0
        """
    }

    /// Slack's window 1180 wide: the channel's pane (a dialog, x 0…840) and beside it the thread's (x 840…1180, its list
    /// 340 wide), the thread's composer focused. The thread: A's long root, "3 replies" (no message's id), two of A's
    /// short follow-ons, then B's long reply, the latest.
    static let slackThread = """
    AXWindow/AXStandardWindow (0,0,1180,800) title=T5|nl=0
      AXWebArea (0,0,1180,800) title=T5|nl=0
        AXGroup dom=p-client_container (0,0,1180,800)
          AXGroup/AXApplicationDialog dom=p-view_contents--primary (0,0,840,800) title=T7|nl=0
            AXList/AXContentList (0,40,840,640) title=T8|nl=0
              AXGroup id=message-list_1700000000.000100 (0,40,840,60)
                AXStaticText (76,50,400,23) val=T30|nl=0
            AXGroup (0,700,840,100)
              AXTextArea (20,710,800,40) val=T1|nl=1
          AXGroup/AXLandmarkComplementary dom=p-view_contents--secondary (840,0,340,800) title=T6|nl=0
            AXToolbar (840,0,340,40) title=T6|nl=0
            AXList/AXContentList (840,40,340,640) title=T6|nl=0
    \(pageMessage(40, id: "1700000001.000100", sender: true))
              AXGroup (840,160,340,30)
                AXStaticText (850,165,100,20) val=T9|nl=0
    \(pageMessage(190, id: "1700000002.000100", sender: false))
    \(pageMessage(230, id: "1700000003.000100", sender: false))
    \(pageMessage(270, id: "1700000004.000100", sender: true))
            AXGroup (840,700,340,100)
              AXTextArea (850,710,320,40) val=T1|nl=1 <== FOCUSED
    """

    /// A: Slack's thread in its page, the walk telling sides as it does by default: no message labelled, so B's long last
    /// message is never the user's.
    @Test func aSlackThreadInAPageIsNeverToldBySides() throws {
        let (source, messages) = try read(Self.slackThread)
        #expect(messages.count == 4, "the thread's messages: \(messages)")
        #expect(messages.allSatisfy { Self.side($0) == "none" }, "labelled in a page: \(messages)")
        #expect(!FrontContext(app: "Slack", source: source).latestIsYours, "B's last message taken for the user's: \(messages)")
    }

    /// The same narrow layout in a native window 340 wide (the list x 0…340): each row a sender, the time (`linked`: a
    /// link, else a plain text) and a text; long ones x 76…330, a follow-on's time x 5…45 and its short text x 76…196.
    static func nativeThread(linked: Bool) -> String {
        func time(_ x: Int, _ y: Int) -> String {
            linked ? "AXLink (\(x),\(y),40,16) title=T5|nl=0" : "AXStaticText (\(x),\(y),40,16) val=T5|nl=0"
        }
        func long(_ y: Int) -> [String] {
            ["        AXGroup (0,\(y),340,120)", "          AXStaticText (76,\(y + 4),60,23) val=T9|nl=0",
             "          \(time(144, y + 8))", "          AXStaticText (76,\(y + 31),254,85) val=T200|nl=0"]
        }
        func short(_ y: Int) -> [String] {
            ["        AXGroup (0,\(y),340,40)", "          \(time(5, y + 8))",
             "          AXStaticText (76,\(y + 4),120,23) val=T20|nl=0"]
        }
        let lines = ["AXWindow (0,0,340,800) title=T5|nl=0", "  AXGroup (0,0,340,800)", "    AXScrollArea (0,40,340,640)",
                     "      AXList (0,40,340,640)"]
            + long(40) + short(160) + short(200) + long(240)
            + ["    AXTextArea (10,710,320,40) val=T1|nl=1 <== FOCUSED"]
        return lines.joined(separator: "\n")
    }

    /// B: that layout in a native list of an app that isn't a bubble chat (Slack's, Discord's, Teams'), told as the
    /// reader tells it: no labels, the last message not the user's, whether the time is a link or not.
    @Test(arguments: [slack, "com.hnc.Discord", "com.microsoft.teams2"], [true, false])
    func aNativeListOfAnotherAppIsNeverToldBySides(app: String, linked: Bool) throws {
        let (source, messages) = try read(Self.nativeThread(linked: linked), app: app)
        #expect(messages.count == 4, "\(app): \(messages)")
        #expect(messages.allSatisfy { Self.side($0) == "none" }, "\(app): labelled: \(messages)")
        #expect(!FrontContext(app: "Chat", source: source).latestIsYours, "\(app): the last taken for the user's: \(messages)")
    }

    // MARK: Bubble chats

    static let theirs = (40, 400), mine = (500, 960)

    /// A chat 1000 wide whose messages are rows of a list at (0,0,1000,800), a text in each spanning `spans` (x from,
    /// x to); a row in `links` (its index) also holds a link (a time) spanning the x range given, before its text. Native
    /// (a table's rows and cells), or in a page (`page`: a web area on the way up, a list of groups).
    static func bubbles(_ spans: [(Int, Int)], links: [Int: (Int, Int)] = [:], page: Bool = false) -> String {
        let (list, row, cell) = page ? ("AXList", "AXGroup", "AXGroup") : ("AXTable", "AXRow", "AXCell")
        var lines = ["AXWindow (0,0,1000,900) title=T8|nl=0",
                     page ? "  AXWebArea (0,0,1000,900) title=T8|nl=0" : "  AXGroup (0,0,1000,900)",
                     "    AXScrollArea (0,0,1000,800)", "      \(list) (0,0,1000,800)"]
        for (index, span) in spans.enumerated() {
            let y = index * 60
            lines.append("        \(row) (0,\(y),1000,60)")
            lines.append("          \(cell) (0,\(y),1000,60)")
            if let link = links[index] {
                lines.append("            AXLink (\(link.0),\(y + 10),\(link.1 - link.0),20) title=T5|nl=0")
            }
            lines.append("            AXStaticText (\(span.0),\(y + 10),\(span.1 - span.0),40) val=T\(24 + index * 2)|nl=0")
        }
        lines.append("    AXTextArea (0,820,1000,60) val=T1|nl=1 <== FOCUSED")
        return lines.joined(separator: "\n")
    }

    /// C: a native bubble chat of each bubble chat app, told as the reader tells it: "them" and "me" as before, and the
    /// latest the user's where it is on the right.
    @Test(arguments: bubbleChats)
    func aBubbleChatAppsNativeListIsToldBySides(app: String) throws {
        let (source, messages) = try read(Self.bubbles([Self.theirs, Self.mine, Self.theirs, Self.mine]), app: app)
        #expect(messages.map(Self.side) == ["them", "me", "them", "me"], "\(app): \(messages)")
        #expect(FrontContext(app: "Chat", source: source).latestIsYours, "\(app): the user's last not theirs: \(messages)")
        let (other, others) = try read(Self.bubbles([Self.mine, Self.theirs, Self.mine, Self.theirs]), app: app)
        #expect(others.map(Self.side) == ["me", "them", "me", "them"], "\(app): \(others)")
        #expect(!FrontContext(app: "Chat", source: other).latestIsYours, "\(app): the other side's last taken: \(others)")
    }

    /// D: the bubble chat apps, by bundle id in any case.
    @Test(arguments: bubbleChats + ["org.telegram.desktop", "COM.TENCENT.XINWECHAT", "com.apple.mobilesms", "Net.WhatsApp.WhatsApp"])
    func theseAppsAreBubbleChats(app: String) {
        #expect(ConversationRows.isBubbleChat(app), "\(app)")
    }

    @Test(arguments: [slack, "com.hnc.Discord", "com.microsoft.teams2", "com.google.Chrome", "com.apple.Safari"])
    func otherAppsAreNoBubbleChats(app: String) {
        #expect(!ConversationRows.isBubbleChat(app), "\(app)")
    }

    // MARK: Links left out of a row's side

    /// E: WeChat's native list, the user's last message (x 500…960) with a link (a time) at the far left (x 10…60): still
    /// the user's, its link not in the box its side is judged by.
    @Test func aLinkAtTheFarLeftOfTheUsersRowLeavesItTheirs() throws {
        let dump = Self.bubbles([Self.theirs, Self.mine, Self.theirs, Self.mine], links: [3: (10, 60)])
        let (source, messages) = try read(dump, app: "com.tencent.xinWeChat")
        #expect(messages.map(Self.side) == ["them", "me", "them", "me"], "\(messages)")
        #expect(FrontContext(app: "WeChat", source: source).latestIsYours, "the user's last not theirs: \(messages)")
    }

    /// E, the rows' own rule (`ConversationRows.messages`): a link at the far right of the other side's row and one at the
    /// far left of the user's leave each on its side; the links' texts stay in the messages.
    @Test func linkPiecesAreLeftOutOfARowsSide() {
        typealias Piece = ConversationRows.Piece
        let pieces = [
            Piece(text: "see you at ten", row: 1, frame: CGRect(x: 500, y: 70, width: 460, height: 40)),
            Piece(text: "10:32", row: 1, link: true, frame: CGRect(x: 10, y: 70, width: 50, height: 20)),
            Piece(text: "the menu", row: 2, link: true, frame: CGRect(x: 900, y: 10, width: 60, height: 20)),
            Piece(text: "shall we meet?", row: 2, frame: CGRect(x: 40, y: 10, width: 360, height: 40)),
        ]
        let messages = ConversationRows.messages(pieces, list: CGRect(x: 0, y: 0, width: 1000, height: 800))
        #expect(messages == ["them: shall we meet? the menu", "me: 10:32 see you at ten"], "\(messages)")
    }

    // MARK: A bubble-looking chat in a page

    /// F: a web chat laid out as bubbles (theirs on the left, the user's on the right) in a page, the walk telling sides
    /// as it does by default: no labels.
    @Test func aBubbleLookingChatInAPageIsNeverToldBySides() throws {
        let (source, messages) = try read(Self.bubbles([Self.theirs, Self.mine, Self.theirs, Self.mine], page: true))
        #expect(messages.count == 4, "\(messages)")
        #expect(messages.allSatisfy { Self.side($0) == "none" }, "labelled in a page: \(messages)")
        #expect(!FrontContext(app: "Chat", source: source).latestIsYours, "\(messages)")
    }
}
