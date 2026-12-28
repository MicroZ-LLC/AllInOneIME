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

    static func host(_ store: LearnedStore = store()) throws -> FakeHost {
        let session = try RimeFixture.session()
        let dictionary = try #require(RimeService.shared.englishDictionary(waitingUpTo: 30))
        var config = Config.default
        config.uiLanguage = "en"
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
