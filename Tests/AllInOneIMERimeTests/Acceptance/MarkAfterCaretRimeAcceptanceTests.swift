import AllInOneIMECore
import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMERime

enum CaretMark {
    static let chinese: [String: String] = [".": "。", ",": "，", ":": "："]
    static let movingKeys: [String: KeyEvent] = [
        "left": KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}"), "right": KeyEvent(keyCode: VirtualKey.right, characters: "\u{F703}"),
        "up": KeyEvent(keyCode: VirtualKey.up, characters: "\u{F700}"), "down": KeyEvent(keyCode: VirtualKey.down, characters: "\u{F701}"),
        "home": KeyEvent(keyCode: VirtualKey.home, characters: "\u{F729}"), "end": KeyEvent(keyCode: VirtualKey.end, characters: "\u{F72B}"),
        "pageUp": KeyEvent(keyCode: VirtualKey.pageUp, characters: "\u{F72C}"), "pageDown": KeyEvent(keyCode: VirtualKey.pageDown, characters: "\u{F72D}"),
        "tab": KeyEvent(keyCode: VirtualKey.tab, characters: "\t"), "escape": KeyEvent(keyCode: VirtualKey.escape, characters: "\u{1B}"),
        "backspace": KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}"),
        "forwardDelete": KeyEvent(keyCode: VirtualKey.forwardDelete, characters: "\u{F728}"),
    ]

    static func session(learns: Bool = true) throws -> RimeSession {
        let session = try RimeFixture.session()
        try #require(session.selectSchema("rime_ice"))
        session.learns = learns
        return session
    }

    static func event(_ character: Character) -> KeyEvent {
        character == " " ? space : key(character, modifiers: character == ":" ? .shift : [])
    }

    @discardableResult
    static func press(_ character: Character, _ session: RimeSession) -> Bool {
        let mapped = RimeKey.map(event(character))!
        return session.processKey(mapped.keycode, mask: mapped.mask)
    }

    static func type(_ text: String, _ session: RimeSession) { for character in text { press(character, session) } }

    final class Page {
        let session: RimeSession, composer: Composer
        private(set) var before: String, after = ""

        init(_ before: String = "", learns: Bool = true) throws {
            session = try CaretMark.session(learns: learns)
            composer = Composer(engine: session)
            self.before = before
            composer.characterBeforeCaret = { [unowned self] in self.before.last }
        }

        var text: String { before + after }
        var holdsNothing: Bool { !composer.isComposing && !session.snapshot().isComposing }

        @discardableResult
        func press(_ event: KeyEvent) -> Bool {
            let response = composer.handleKeyDown(event)
            before += Paging.putIn(response.effects).joined()
            if !response.handled, let text = event.printableText { before += text }
            return response.handled
        }

        func type(_ text: String) { for character in text { press(CaretMark.event(character)) } }

        func caret(behind place: Int) {
            let all = text
            (before, after) = (String(all.prefix(place)), String(all.dropFirst(place)))
        }
    }

    final class Click: @unchecked Sendable { var seen = false }

    static func field() throws -> (host: FakeHost, click: Click) {
        var config = Config.default
        config.uiLanguage = "en"
        config.inputLanguages = [.chinese, .english]
        config.defaultInput = .chinese
        config.autocomplete = false
        let fixed = config, rime = try session(), click = Click()
        var services = SessionServices(loadSettings: { fixed })
        services.levelOne = { .engine(rime) }
        services.buttonUsedWithin = { _ in click.seen }
        services.pointerUsedWithin = { _ in click.seen }
        let host = FakeHost(services: services)
        host.appTypesKeys = true
        host.focus()
        return (host, click)
    }
}

extension RimeEngineTests {
    @Suite(.enabled(if: WheelPagingRime.dataAvailable || RimeFixture.dataRequired, "needs rime-ice's data (make deps)"))
    struct MarkAfterCaretRimeAcceptanceTests {
        private func goesInAtOnce(_ mark: String, learns: Bool) throws {
            for digit in "0123456789" {
                let session = try CaretMark.session(learns: learns)
                #expect(!CaretMark.press(digit, session) && session.takeCommit() == nil, "librime took the digit \(digit)")
                session.forgetTypedDigit()
                #expect(CaretMark.press(Character(mark), session), "\(digit), then \(mark): not taken")
                let put = session.takeCommit(), after = session.snapshot()
                #expect(put == CaretMark.chinese[mark], "\(digit), then \(mark): \(put ?? "nothing put in"), \(after)")
                #expect(!after.isComposing && session.rawInput.isEmpty, "\(digit), then \(mark): \(after)")
            }
        }

        @Test(arguments: [".", ",", ":"])
        func e1_withoutThatLibrimeHoldsTheMarkAfterADigit(mark: String) throws {
            let session = try CaretMark.session()
            #expect(!CaretMark.press("5", session))
            #expect(CaretMark.press(Character(mark), session))
            let put = session.takeCommit(), after = session.snapshot()
            #expect(put == nil && after.isComposing && session.rawInput == mark, "5, then \(mark): \(put ?? "nothing put in"), \(after)")
            #expect([after.preedit, after.candidates.first?.text].contains(mark), "5, then \(mark): \(after)")
        }

        @Test(arguments: [".", ",", ":"])
        func e1_theChineseMarkGoesInAtOnceWhenTheDigitIsForgotten(mark: String) throws { try goesInAtOnce(mark, learns: true) }

        @Test(arguments: [".", ",", ":"])
        func e3_inPrivateModeTooTheChineseMarkGoesInAtOnce(mark: String) throws { try goesInAtOnce(mark, learns: false) }

        @Test(arguments: [".", ",", ":"])
        func e3_inPrivateModeWithoutThatTheMarkGoesInAsASCII(mark: String) throws {
            let session = try CaretMark.session(learns: false)
            #expect(!CaretMark.press("5", session))
            #expect(CaretMark.press(Character(mark), session))
            let put = session.takeCommit(), after = session.snapshot()
            #expect(put == mark && !after.isComposing && session.rawInput.isEmpty, "5, then \(mark): \(put ?? "nothing put in"), \(after)")
        }

        @Test(arguments: ["", "n", "nihao", "N2024", "ni hao", "nihao ", "nihao1"])
        func e2_withNoDigitTypedForgettingItChangesNothing(typed: String) throws {
            let asked = try CaretMark.session(), left = try CaretMark.session()
            for session in [asked, left] { CaretMark.type(typed, session) }
            let before = asked.snapshot(), letters = asked.rawInput
            for _ in 0..<2 { asked.forgetTypedDigit() }
            #expect(asked.snapshot() == before && asked.rawInput == letters, "\(typed): \(asked.rawInput) \(asked.snapshot()), it was \(letters) \(before)")
            #expect(asked.takeCommit() == left.takeCommit(), "\(typed): the text put in")
            for character in " ." {
                let taken = (CaretMark.press(character, asked), CaretMark.press(character, left)), put = (asked.takeCommit(), left.takeCommit())
                #expect(taken.0 == taken.1 && put.0 == put.1, "\(typed), then '\(character)': \(taken) \(put)")
                #expect(asked.snapshot() == left.snapshot(), "\(typed), then '\(character)': \(asked.snapshot()), not \(left.snapshot())")
            }
        }

        @Test(arguments: ["n", "nihao", "ni hao"], [".", ",", ":"])
        func e2_aDigitTypedBeforeThePinyinChangesNothingForAMarkTypedInIt(pinyin: String, mark: String) throws {
            for moved in [false, true] {
                let digit = try CaretMark.Page("好"), plain = try CaretMark.Page("好"), told = "5, \(moved ? "back behind 好, " : "")\(pinyin), then \(mark)"
                digit.type("5")
                if moved { digit.caret(behind: 1) }
                digit.type(pinyin)
                plain.type(pinyin)
                try #require(digit.session.snapshot().isComposing && digit.session.snapshot() == plain.session.snapshot())
                let taken = (digit.press(CaretMark.event(Character(mark))), plain.press(CaretMark.event(Character(mark))))
                let expected = moved ? plain.text + "5" : "好5" + plain.text.dropFirst()
                #expect(taken.0 == taken.1 && digit.text == expected, "\(told): \(digit.text), without the 5: \(plain.text)")
                #expect(digit.session.snapshot() == plain.session.snapshot() && digit.session.rawInput == plain.session.rawInput,
                        "\(told): \(digit.session.snapshot()), without the 5: \(plain.session.snapshot())")
            }
        }

        @Test(arguments: [("gongshi", "no digit"), ("yishi", "a digit after it"), ("jishi", "a digit before it")])
        func e2_aWordPickedJustBeforeIsStillLearned(letters: String, typed: String) throws {
            let session = try CaretMark.session(), composer = Composer(engine: session)
            let pages = Paging.pages(letters, composer)
            let word = try #require(pages.dropFirst().joined().first { $0.count == 2 && $0.unicodeScalars.allSatisfy(\.properties.isIdeographic) }, "\(pages)")
            let rank = try #require(Array(pages.joined()).firstIndex(of: word))
            for _ in 0..<2 {
                if typed == "a digit before it" { #expect(!CaretMark.press("5", session)) }
                try Paging.learn(word, for: letters, composer, times: 1)
                if typed == "a digit after it" { #expect(!CaretMark.press("5", session)) }
                session.forgetTypedDigit()
            }
            let after = Paging.pages(letters, composer), learned = try #require(Array(after.joined()).firstIndex(of: word), "\(word): \(after)")
            #expect(learned < rank, "\(word) for \(letters), \(typed): at \(learned), it was at \(rank) before it was picked twice")
        }

        @Test(arguments: [".", ",", ":"], [true, false])
        func e4_behindAChineseWordTheMarkIsChineseAfterATypedDigit(mark: String, learns: Bool) throws {
            let page = try CaretMark.Page("好", learns: learns), chinese = try #require(CaretMark.chinese[mark])
            page.type("5")
            #expect(page.text == "好5")
            page.caret(behind: 1)
            #expect(page.press(CaretMark.event(Character(mark))) && page.text == "好" + chinese + "5" && page.holdsNothing,
                    "\(mark) behind 好: \(page.text), \(page.session.snapshot())")
        }

        @Test(arguments: [".", ",", ":"], [true, false])
        func e4_behindADigitTheMarkIsASCII(mark: String, learns: Bool) throws {
            for typed in ["", "5", "好5"] {
                let page = try CaretMark.Page(typed.isEmpty ? "15" : "", learns: learns)
                if typed == "好5" { page.type("hao 5") } else { page.type(typed) }
                let before = page.text
                page.type(mark)
                #expect(page.text == before + mark && page.holdsNothing, "\(mark) behind \(before): \(page.text), \(page.session.snapshot())")
            }
            let back = try CaretMark.Page("好", learns: learns)
            back.type("5")
            back.caret(behind: 1)
            back.caret(behind: 2)
            back.type(mark)
            #expect(back.text == "好5" + mark && back.holdsNothing, "\(mark) behind 好5 again: \(back.text)")
        }

        @Test(arguments: ["3.14", "10:30", "1,024", "3.14 10:30", "10:30:15 1,024.5"], [true, false])
        func e4_numbersComeOutAsTyped(number: String, learns: Bool) throws {
            let page = try CaretMark.Page(learns: learns)
            for (typed, character) in number.enumerated() {
                page.press(CaretMark.event(character))
                #expect(page.text == String(number.prefix(typed + 1)) && page.holdsNothing, "\(number): \(page.text), \(page.session.snapshot())")
            }
        }

        @Test func e4_numbersAmongChineseWordsAndTheMarkBehindThem() throws {
            let page = try CaretMark.Page()
            page.type("nihao 3.14nihao .")
            #expect(page.text == "你好3.14你好。" && page.holdsNothing, "\(page.text)")
        }

        @Test(arguments: CaretMark.movingKeys.keys.sorted())
        func e4_afterAKeyThatMovesTheCaretTheMarkFollowsTheTextBeforeIt(name: String) throws {
            let moves = try #require(CaretMark.movingKeys[name])
            for (mark, chinese) in CaretMark.chinese {
                let page = try CaretMark.Page("好")
                page.type("5")
                #expect(!page.press(moves), "\(name) is the app's")
                page.caret(behind: 1)
                #expect(page.press(CaretMark.event(Character(mark))) && page.before == "好" + chinese && page.holdsNothing,
                        "5, \(name), then \(mark) behind 好: \(page.before), \(page.session.snapshot())")
            }
        }

        @Test(arguments: [("left", "right"), ("home", "end"), ("up", "down")])
        func e4_backBehindTheDigitTheMarkIsASCII(away: String, back: String) throws {
            let keys = (away: try #require(CaretMark.movingKeys[away]), back: try #require(CaretMark.movingKeys[back]))
            for mark in CaretMark.chinese.keys {
                let page = try CaretMark.Page("好")
                page.type("5")
                page.press(keys.away)
                page.caret(behind: 1)
                page.press(keys.back)
                page.caret(behind: 2)
                #expect(page.press(CaretMark.event(Character(mark))) && page.text == "好5" + mark && page.holdsNothing,
                        "5, \(away) and \(back), then \(mark): \(page.text), \(page.session.snapshot())")
            }
        }

        @Test func e4_afterPinyinThatWasGivenUpTheMarkFollowsTheTextBeforeTheCaret() throws {
            let page = try CaretMark.Page("好")
            page.type("5ni")
            Paging.escape(page.composer)
            try #require(page.text == "好5" && page.holdsNothing)
            page.caret(behind: 1)
            #expect(page.press(CaretMark.event(".")) && page.before == "好。" && page.holdsNothing, "\(page.before), \(page.session.snapshot())")
        }

        @Test(arguments: ["click", "left", "left right"])
        func e4_inTheSessionTheMarkFollowsTheCharacterTheCaretWasMovedBehind(way: String) throws {
            for (mark, chinese) in CaretMark.chinese {
                let (host, click) = try CaretMark.field()
                host.type("nihao 5")
                try #require(host.document == "你好5")
                if way == "click" {
                    click.seen = true
                    host.send(.commit)
                    host.caretOffset = 2
                }
                for name in way.split(separator: " ").map(String.init) where name != "click" {
                    host.press(try #require(CaretMark.movingKeys[name]))
                    host.caretOffset = name == "left" ? 2 : 3
                }
                host.press(CaretMark.event(Character(mark)))
                let wanted = way == "left right" ? "你好5" + mark : "你好" + chinese + "5"
                #expect(host.document == wanted && !host.composer.isComposing,
                        "nihao 5, \(way), then \(mark): \(host.document), not \(wanted), \(host.composer.engineState)")
            }
        }
    }
}
