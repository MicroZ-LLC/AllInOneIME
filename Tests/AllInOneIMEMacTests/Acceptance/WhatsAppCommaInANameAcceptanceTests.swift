import AllInOneIMECore
import Foundation
import Testing

struct WhatsAppCommaInANameAcceptanceTests {
    typealias W = WhatsAppWindow
    typealias Typed = WhatsAppTypedWordsAcceptanceTests

    static let names = ["Brown, Anna", "Anna, Ben & Carla", "Brown, Anna, Ben and the Book Club", "安娜，小王和小李"]

    static func chat(_ texts: [String], with name: String, at time: String, mineFirst: Bool = false) -> [ChatRow] {
        texts.enumerated().map { ($0 % 2 == 0) == mineFirst ? W.mine($1, to: name, at: time) : W.theirs($1, from: name, at: time) }
    }

    static func typed(_ rows: [ChatRow], with name: String) throws -> String? { try W(rows: rows, title: name).element.typing(in: W.app).messages }

    @Test(arguments: names, [1, 2, 4])
    func whatPeopleWroteDecidesTheTypingLanguageOfAShortChatWhateverCommasItsNameHas(name: String, count: Int) throws {
        for (time, mineFirst) in Typed.times.flatMap({ [($0, true), ($0, false)] }) {
            let chinese = Self.chat(Array(Typed.chinese.prefix(count)), with: name, at: time, mineFirst: mineFirst)
            let english = Self.chat(Array(Typed.english.prefix(count)), with: name, at: time, mineFirst: mineFirst)
            for rows in [chinese, [W.day("Mon, Dec. 21")] + chinese + [W.note("Ben left", as: "AXStaticText").wide(80)]] {
                let read = try Self.typed(rows, with: name)
                #expect(Typed.decided(read) == .chinese, "\(name), \(time): \(read ?? "nothing")")
            }
            let read = try Self.typed(english, with: name)
            #expect(Typed.decided(read) == .english, "\(name), \(time): \(read ?? "nothing")")
        }
    }

    @Test(arguments: names, Typed.times)
    func theWordsOfTheLabelNeverDecideWhereOnlyShortAnswersOrNoWordsAreWritten(name: String, time: String) throws {
        let short = try Self.typed(Self.chat(["好", "嗯", "行"], with: name, at: time), with: name)
        #expect(Typed.decided(short) == .chinese, "short answers: \(short ?? "nothing")")
        let wordless = Self.chat(["👍", "8", "😀", "12"], with: name, at: time), photos = (1...3).map { _ in W.photo(to: name, at: time) }
        for rows in [wordless, photos, ["5 seconds", "1 minute"].map { W.voice($0, to: name) }] {
            let read = try Self.typed(rows, with: name)
            #expect(Typed.decided(read) == nil, "no words: \(read ?? "nothing")")
        }
    }

    @Test(arguments: names, Typed.times)
    func aTextKeepsAllItsWordsAndGetsNoneOfTheNameOrTheTime(name: String, time: String) throws {
        for text in Typed.texts {
            for row in [W.mine(text, to: name, at: time), W.theirs(text, from: name, at: time)] {
                let read = try #require(try Self.typed([row], with: name))
                #expect(Typed.words(read) == Typed.words(text) + (time == W.today ? [] : Typed.words(W.date)), "\(name): \(row.told)")
                #expect(Typed.decided(read) == Typed.decided(text))
            }
        }
    }
}
