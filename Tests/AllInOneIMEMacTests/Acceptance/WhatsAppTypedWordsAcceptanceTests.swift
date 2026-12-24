import AllInOneIMECore
import CoreGraphics
import Foundation
import Testing

struct WhatsAppTypedWordsAcceptanceTests {
    typealias W = WhatsAppWindow

    static let chinese = ["在吗", "在的，你说", "晚上一起吃饭吗", "好啊，叫上小王"]
    static let english = ["Are you there", "Yes, tell me", "Shall we eat out", "Sure, ask Ben too"]
    static let times = [W.earlier, W.today]

    static func chat(_ texts: [String], at time: String = W.earlier, mineFirst: Bool = false) -> [ChatRow] {
        texts.enumerated().map { ($0 % 2 == 0) == mineFirst ? W.mine($1, at: time) : W.theirs($1, at: time) }
    }

    static func whole(_ rows: [ChatRow]) -> String { String(rows.map(\.told).joined(separator: "\n").suffix(AutoLanguage.scanned)) }

    static func decided(_ messages: String?) -> Language? {
        AutoLanguage.decision(before: nil, remembered: nil, messages: messages, among: [.english, .chinese])?.language
    }

    static func typed(_ rows: [ChatRow]) throws -> String? { try W(rows: rows).element.typing(in: W.app).messages }

    @Test(arguments: [1, 2, 4], times)
    func whatPeopleWroteDecidesTheTypingLanguageOfAShortChat(count: Int, time: String) throws {
        for mineFirst in [true, false] {
            let chinese = Self.chat(Array(Self.chinese.prefix(count)), at: time, mineFirst: mineFirst)
            let english = Self.chat(Array(Self.english.prefix(count)), at: time, mineFirst: mineFirst)
            let left = W.note("Ben left", as: "AXStaticText").wide(80)
            #expect(Self.decided(Self.whole(chinese)) == .english, "premise: WhatsApp's own words outweigh what is written")
            #expect(Self.decided(try Self.typed(chinese)) == .chinese)
            #expect(Self.decided(try Self.typed([W.day("Mon, Dec. 21")] + chinese + [left])) == .chinese)
            #expect(Self.decided(try Self.typed(english)) == .english)
        }
    }

    @Test(arguments: times)
    func theDateBesideEachMessageNeverDecides(time: String) throws {
        let short = try Self.typed(Self.chat(["好", "嗯", "行"], at: time)), wordless = try Self.typed(Self.chat(["👍", "8", "😀", "12"], at: time))
        #expect(Self.decided(short) == .chinese, "short answers: \(short ?? "nothing")")
        #expect(Self.decided(wordless) == nil, "no words: \(wordless ?? "nothing")")
    }

    @Test func theMarkOfTheOtherWritingDirectionCountsTheSame() throws {
        for rows in [Self.chat(Self.chinese), Self.chat(Self.english), [W.photo()]] {
            var turned = rows
            for index in turned.indices { turned[index].told = rows[index].told.replacingOccurrences(of: W.mark, with: "\u{200F}") }
            #expect(try Self.typed(turned) == Self.typed(rows))
        }
    }

    static let texts = [
        "Bread, milk, and two eggs", "Ask Ben, Carla, or me", "好的，明天见，别忘了带书", "我到了, 你呢", "好的,明天见", "苹果、梨、葡萄",
        "Let us meet at the door, 5:30", "我们在门口见，5:30", "我们几点见，下午三点", "Room 12, floor 3, seat 8", "一共三本书，25", "5:30", "8",
    ]

    static func words(_ text: String) -> [String] { text.split { $0.isWhitespace || ",，、".contains($0) }.map(String.init) }

    @Test(arguments: texts, times)
    func aTextKeepsAllItsWordsWhateverCommasNumbersAndTimesItHolds(text: String, time: String) throws {
        for row in [W.mine(text, at: time), W.theirs(text, at: time)] {
            let read = try #require(try Self.typed([row]))
            #expect(Self.words(read) == Self.words(text) + (time == W.today ? [] : Self.words(W.date)))
            #expect(Self.decided(read) == Self.decided(text))
        }
    }

    @Test(arguments: [1, 2, 4])
    func voiceMessagesAndPhotosWithoutWordsLeaveTheTypingLanguageAsItIs(count: Int) throws {
        let voice = ["5 seconds", "12 seconds", "1 minute", "40 seconds"].prefix(count).map { W.voice($0) }
        let photos = Self.times.map { Array(repeating: W.photo(at: $0), count: count) }
        for rows in [voice] + photos + [voice + photos[0] + photos[1]] {
            #expect(Self.decided(Self.whole(rows)) == .english, "premise: WhatsApp's own words are English")
            #expect(Self.decided(try Self.typed(rows)) == nil)
            #expect(Self.decided(try Self.typed(rows + [W.theirs("在吗")])) == .chinese)
        }
    }

    @Test(arguments: [1, 2, 4])
    func aDescriptionWithoutMarksGoesInWholeAsBefore(count: Int) throws {
        for texts in [Self.chinese, Self.english] {
            let rows = Self.chat(Array(texts.prefix(count))).map(\.unmarked)
            #expect(try Self.typed(rows) == Self.whole(rows))
        }
        let unmarked = W.theirs("Good morning").unmarked
        #expect(try Self.typed([unmarked, W.mine("It is")]) == unmarked.told + "\nIt is\nMarch 23")
    }

    @Test(arguments: ["AXTable", "AXList", "AXOutline"], ["", "ChatMessagesTableView"])
    func anotherListInWhatsAppGivesItsRowsWholeAsBefore(role: String, id: String) throws {
        let rows = Self.chat(Self.english), pane = W(rows: []).pane
        let texts = rows.enumerated().map { (text: $1.told, frame: CGRect(x: pane.minX + 16, y: 100 + CGFloat($0) * 40, width: 300, height: 36)) }
        let window = W(rows: [], realList: .list(role, pane, id: id, texts))
        #expect(try window.element.typing(in: W.app).messages == Self.whole(rows))
    }

    static func bytes(_ lines: [String]) -> [[UInt8]] { lines.map { Array($0.utf8) } }

    @Test(arguments: times)
    func aReplyGetsEveryDescriptionWholeByteForByte(time: String) throws {
        let rows = [
            W.theirs("Bread, milk, and two eggs", at: time), W.mine("好的，明天见", at: time), W.photo(at: time), W.voice("5 seconds"),
            W.theirs("Good", at: time).unmarked, W.mine("See you at the door, 5:30", at: time),
        ]
        #expect(Self.bytes(try W(rows: rows).reply().messages) == Self.bytes(rows.lines))
        for row in rows { #expect(Self.bytes(try W(rows: [row]).reply().messages) == Self.bytes([row.told])) }
    }
}
