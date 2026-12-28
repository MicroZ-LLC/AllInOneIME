import AllInOneIMETestSupport
@testable import AllInOneIMECore
@testable import AllInOneIMERime
import Foundation
import Testing

extension RimeEngineTests {
    @Test(arguments: ["yygq", "wsm", "css", "hhh"])
    func lettersPutInTwiceInARowComeFirstUntilChineseIsPicked(letters: String) throws {
        let host = try LettersTyped.host()
        let chinese = try #require(LettersTyped.shown(letters, host).first)
        try #require(chinese.containsHan, "\(chinese)")
        LettersTyped.enter(letters, host)
        let once = LettersTyped.shown(letters, host)
        #expect(once.first == chinese && once.dropFirst().first == letters, "\(once)")
        LettersTyped.enter(letters, host)
        let twice = LettersTyped.shown(letters, host)
        #expect(twice.first == letters && twice.dropFirst().first == chinese, "\(twice)")
        #expect(twice.filter { $0 == letters }.count == 1, "\(twice)")
        host.type(letters)
        host.press(key("2"))
        #expect(host.document.hasPrefix(letters + letters) && host.document.hasSuffix(chinese), "\(host.document)")
        #expect(LettersTyped.shown(letters, host).first == chinese)
    }

    @Test(arguments: ["women", "nihao", "shi", "hao", "de", "xian"])
    func wholePinyinPutInAsTypedKeepsItsOrder(pinyin: String) throws {
        let store = LettersTyped.store()
        let host = try LettersTyped.host(store)
        let before = LettersTyped.shown(pinyin, host)
        for _ in 0..<3 { LettersTyped.enter(pinyin, host) }
        #expect(LettersTyped.shown(pinyin, host) == before && !store.keepsAnything)
    }

    @Test(arguments: ["wsm", "css"])
    func afterRemovingTheLettersSpacePutsInTheHighlightedRow(letters: String) throws {
        let store = LettersTyped.store()
        let host = try LettersTyped.host(store, layout: .vertical)
        store.typedAsLetters(letters)
        host.type(letters)
        host.press(FakeHost.down)
        let before = host.composer.engineState
        try #require(before.candidates.count > 2 && before.candidates[1].text == letters && before.highlighted == 1)
        host.press(KeyEvent(keyCode: VirtualKey.forwardDelete, characters: "\u{F728}", modifiers: .control))
        let after = host.composer.engineState
        #expect(!after.candidates.contains { $0.text == letters } && after.highlighted == 1, "\(after)")
        let word = try #require(after.candidates.dropFirst().first).text
        #expect(word == before.candidates[2].text)
        host.press(FakeHost.space)
        let rest = host.composer.engineState
        #expect(rest.isComposing ? rest.preedit.hasPrefix(word) : host.document == word, "\(rest.preedit) \(host.document)")
        for _ in 0..<3 where host.composer.engineState.isComposing { host.press(FakeHost.escape) }
        #expect(!LettersTyped.shown(letters, host).contains(letters))
    }

    @Test func rememberedLettersLeaveLongerPinyinAlone() throws {
        let host = try LettersTyped.host()
        let longer = ["xiaoshuo", "womenshi", "nihao", "wsmne"]
        let before = longer.map { LettersTyped.shown($0, host).first }
        for letters in ["xsw", "wsm", "nih"] { for _ in 0..<2 { LettersTyped.enter(letters, host) } }
        #expect(longer.map { LettersTyped.shown($0, host).first } == before)
    }
}

private enum LettersTyped {
    static func store() -> LearnedStore {
        LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
    }

    static func host(_ store: LearnedStore = store(), layout: CandidateArrangement = .horizontal) throws -> FakeHost {
        let session = try RimeFixture.session()
        let dictionary = try #require(RimeService.shared.englishDictionary(waitingUpTo: 30))
        var config = Config.default
        config.uiLanguage = "en"
        config.candidateLayout = layout
        config.setOrder([Language.chinese, .english])
        let settings = config
        var services = SessionServices(loadSettings: { settings })
        services.levelOne = { .engine(session) }
        services.englishDictionary = { dictionary }
        services.learned = store
        let host = FakeHost(services: services)
        host.focus()
        return host
    }

    static func enter(_ letters: String, _ host: FakeHost) {
        host.type(letters)
        host.press(FakeHost.enter)
    }

    static func shown(_ letters: String, _ host: FakeHost) -> [String] {
        host.type(letters)
        defer { host.press(FakeHost.escape) }
        return host.composer.engineState.candidates.map(\.text)
    }
}
