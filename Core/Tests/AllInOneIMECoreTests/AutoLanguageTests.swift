import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// A field's input language chosen from its context (`AutoLanguage`): the text before the caret, the language the
/// conversation was last typed in, its last messages.
struct AutoLanguageTests {
    @Test func theTextBeforeTheCaretTellsItsLanguageByScript() {
        #expect(AutoLanguage.language(ofText: "我们明天上午开会") == .chinese)
        #expect(AutoLanguage.language(ofText: "Thanks, see you at the standup") == .english)
        #expect(AutoLanguage.language(ofText: "안녕하세요 반갑습니다") == .korean)
        #expect(AutoLanguage.language(ofText: "आप कैसे हैं") == .hindi)
        // Chinese with an English term or two is Chinese; English with a Chinese name is English.
        #expect(AutoLanguage.language(ofText: "我用 GitHub 部署了 kubernetes 的服务") == .chinese)
        #expect(AutoLanguage.language(ofText: "张三 said the build is green again") == .english)
        // Only the last characters count.
        #expect(AutoLanguage.language(ofText: String(repeating: "中文", count: 200) + " " + String(repeating: "word ", count: 60)) == .english)
    }

    @Test func tooLittleCodeAddressesAndPathsTellNothing() {
        #expect(AutoLanguage.language(ofText: "") == nil)
        #expect(AutoLanguage.language(ofText: "好") == nil, "one Han character")
        #expect(AutoLanguage.language(ofText: "ok") == nil, "one word")
        #expect(AutoLanguage.language(ofText: "a b c d") == nil, "words of one letter")
        #expect(AutoLanguage.language(ofText: "https://example.com/some/long/path /usr/local/bin") == nil)
        #expect(AutoLanguage.language(ofText: "let x = foo(bar[0]); if (x) { y = $z; }") == nil)
        #expect(AutoLanguage.language(ofText: "好的 ok go") == nil, "as much of each")
    }

    @Test func theFirstSignalThatAnswersAmongTheUsableLanguagesWins() {
        let both: [Language] = [.chinese, .english]
        #expect(AutoLanguage.decide(before: "今天下午有空吗", remembered: .english, messages: "see you", among: both) == .chinese)
        #expect(AutoLanguage.decide(before: "", remembered: .english, messages: "我们明天见", among: both) == .english)
        #expect(AutoLanguage.decide(before: nil, remembered: nil, messages: "我们明天见", among: both) == .chinese)
        #expect(AutoLanguage.decide(before: "x", remembered: nil, messages: nil, among: both) == nil)
        // Korean text where Korean can't be typed tells nothing: the next signal answers.
        #expect(AutoLanguage.decide(before: "안녕하세요 반갑습니다", remembered: .english, messages: nil, among: both) == .english)
        #expect(AutoLanguage.decide(before: nil, remembered: .korean, messages: nil, among: both) == nil)
    }

    @Test func aConversationIsKeptByAHashNeverItsTitle() throws {
        let key = try #require(AutoLanguage.conversationKey(app: "com.tinyspeck.slackmacgap", title: "general - Acme"))
        #expect(key.count == 64 && !key.contains("general"))
        #expect(AutoLanguage.conversationKey(app: "com.TinySpeck.slackmacgap", title: " general - Acme ") == key)
        #expect(AutoLanguage.conversationKey(app: "com.tinyspeck.slackmacgap", title: "random - Acme") != key)
        #expect(AutoLanguage.conversationKey(app: "com.other", title: "general - Acme") != key)
        #expect(AutoLanguage.conversationKey(app: "com.other", title: "  ") == nil)
        #expect(AutoLanguage.conversationKey(app: nil, title: "general") == nil)
    }

    @Test func aConversationsNameJoinsItsTitleInTheKeyWhereOneWasFound() throws {
        let app = "net.whatsapp.WhatsApp"
        let titleOnly = try #require(AutoLanguage.conversationKey(app: app, title: "WhatsApp"))
        #expect(AutoLanguage.conversationKey(app: app, title: "WhatsApp", name: nil) == titleOnly, "no name: the key of old")
        #expect(AutoLanguage.conversationKey(app: app, title: "WhatsApp", name: "  ") == titleOnly)
        let alice = try #require(AutoLanguage.conversationKey(app: app, title: "WhatsApp", name: "Alice"))
        #expect(alice != titleOnly && alice.count == 64 && !alice.contains("Alice"))
        #expect(AutoLanguage.conversationKey(app: app, title: "WhatsApp", name: " Alice ") == alice)
        #expect(AutoLanguage.conversationKey(app: app, title: "WhatsApp", name: "Bob") != alice)
        #expect(AutoLanguage.conversationKey(app: app, title: "WhatsAppA", name: "lice") != alice, "kept apart")
        #expect(AutoLanguage.conversationKey(app: app, title: nil, name: "Alice") != nil, "a name without a title")
        #expect(AutoLanguage.conversationKey(app: nil, title: "WhatsApp", name: "Alice") == nil)
    }

    @Test func theSignalThatAnsweredIsTold() throws {
        let both: [Language] = [.chinese, .english]
        let before = try #require(AutoLanguage.decision(before: "今天下午有空吗", remembered: .english, messages: nil, among: both))
        #expect(before.language == .chinese && before.signal == .before)
        let remembered = try #require(AutoLanguage.decision(before: "", remembered: .english, messages: "我们明天见", among: both))
        #expect(remembered.language == .english && remembered.signal == .remembered)
        let messages = try #require(AutoLanguage.decision(before: nil, remembered: .korean, messages: "我们明天见", among: both))
        #expect(messages.language == .chinese && messages.signal == .messages)
        #expect(AutoLanguage.decision(before: nil, remembered: nil, messages: "10:02 AM", among: both) == nil)
    }

    @Test func timesAndDatesAreNoMessages() {
        for line in ["下午 2:23", "上午10:05", "10:02 AM", "10:02\u{202F}p.m.", "Yesterday", "Yesterday at 9:41 PM", "今天",
                     "昨天 下午3:00", "星期一", "周日 晚上 8:30", "2026年11月30日", "11/30/26", "Nov 30, 2026", "Monday",
                     "Today at 3 PM", "12"] {
            #expect(AutoLanguage.isTimeOrDate(line), "\(line)")
        }
        for line in ["下午好", "明天见", "ok see you at 3", "Hi.", "Sunday brunch?", "收到", "a", ""] {
            #expect(!AutoLanguage.isTimeOrDate(line), "\(line)")
        }
    }

    @Test func theInterfacesTimesAndNamesDontOutvoteTheMessages() {
        // A Chinese interface: a time over each short English message.
        let chineseInterface = "下午 2:23\nok see you\n下午 2:24\nsounds good\n下午 2:25\nthanks"
        #expect(AutoLanguage.language(ofText: chineseInterface) == nil, "as read, the times tie with the messages")
        #expect(AutoLanguage.messageText(chineseInterface) == "ok see you\nsounds good\nthanks")
        #expect(AutoLanguage.decide(before: nil, remembered: nil, messages: chineseInterface, among: [.chinese, .english]) == .english)
        // English names over short Chinese messages.
        let englishNames = "Mary Anne Johnson\n好的\nMary Anne Johnson\n收到\nMary Anne Johnson\n明天见"
        #expect(AutoLanguage.language(ofText: englishNames) == .english, "as read, the names win")
        #expect(AutoLanguage.messageText(englishNames) == "好的\n收到\n明天见")
        #expect(AutoLanguage.decide(before: nil, remembered: nil, messages: englishNames, among: [.chinese, .english]) == .chinese)
        // A long line twice is a message, not a name; the text before the caret is never filtered.
        let long = "Let's meet at the station tomorrow morning"
        #expect(AutoLanguage.messageText("\(long)\n\(long)") == "\(long)\n\(long)")
        #expect(AutoLanguage.decide(before: "下午 2:23 下午 2:24", remembered: .english, messages: nil, among: [.chinese, .english]) == .chinese)
    }

    @Test func whatIsBeforeTheCaretForEnglishWordsInTheChineseInput() {
        #expect(AutoLanguage.endsInEnglishWord("I "))
        #expect(AutoLanguage.endsInEnglishWord("我说 thanks, "))
        #expect(AutoLanguage.endsInEnglishWord("don't "))
        #expect(!AutoLanguage.endsInEnglishWord("I"), "no space after it")
        #expect(!AutoLanguage.endsInEnglishWord("我们 "))
        #expect(!AutoLanguage.endsInEnglishWord("中文abc "), "letters after Chinese with no space are no word of their own")
        #expect(!AutoLanguage.endsInEnglishWord("v2 "))
        #expect(!AutoLanguage.endsInEnglishWord(nil))
        #expect(AutoLanguage.spaceBefore(after: "abc") && AutoLanguage.spaceBefore(after: "v2"))
        #expect(!AutoLanguage.spaceBefore(after: "你好") && !AutoLanguage.spaceBefore(after: "abc ")
                && !AutoLanguage.spaceBefore(after: "") && !AutoLanguage.spaceBefore(after: nil))
    }

    @Test func theLanguageEachConversationWasTypedInIsKeptTheLatestOnly() throws {
        let file = TestScratch.temporary("conversations-\(UUID().uuidString)").appendingPathComponent("learned.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        let store = LearnedStore(file: file, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
        let start = Date(timeIntervalSince1970: 1_000_000)
        for i in 0..<(LearnedStore.conversationsKept + 3) {
            store.conversationTyped("k\(i)", in: i % 2 == 0 ? .english : .chinese, at: start.addingTimeInterval(Double(i)))
        }
        #expect(store.conversationLanguage("k0") == nil && store.conversationLanguage("k2") == nil, "the oldest dropped")
        #expect(store.conversationLanguage("k3") == .chinese)
        #expect(store.conversationLanguage("k\(LearnedStore.conversationsKept + 2)") == .english)
        #expect(store.flush())
        let again = LearnedStore(file: file, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
        #expect(again.conversationLanguage("k3") == .chinese, "kept in its file")
        let written = try String(contentsOf: file, encoding: .utf8)
        #expect(written.contains("\"k3\"") && written.contains("\"zh\""))
        #expect(again.items(appName: { _ in nil }).isEmpty, "no row of its own")
        again.forgetAll()
        #expect(again.conversationLanguage("k3") == nil)
    }
}

/// The session (`InputSession+AutoLanguage.swift`): when the conversation is asked about, what its answer does.
@Suite(.serialized)
struct AutoLanguageSessionTests {
    static let slack = "com.tinyspeck.slackmacgap"

    static var settings: Config {
        var config = Config.default
        config.uiLanguage = "en"
        config.setOrder([Language.chinese, .english])
        return config
    }

    func host(_ config: Config = Self.settings, learned: LearnedStore? = nil, app: String? = Self.slack, terminal: Bool = false,
              passwordField: Bool? = false) -> FakeHost {
        var services = SessionServices(loadSettings: { config })
        let engine = FakeEngine()
        engine.dictionary["can"] = ["参", "残"]
        services.levelOne = { .engine(engine) }
        services.englishDictionary = { EnglishDictionary(["hello", "can"]) }
        if let learned { services.learned = learned }
        let host = FakeHost(services: services)
        host.app = app
        host.terminal = terminal
        host.appTypesKeys = true
        host.focus()
        if let passwordField { host.send(.passwordField(passwordField, focus: host.session.fieldSession)) }
        return host
    }

    func answer(_ host: FakeHost, title: String? = "general - Acme", before: String? = "", messages: String? = nil) {
        host.send(.conversation(ConversationRead(title: title, before: before, messages: messages), focus: host.session.fieldSession))
    }

    func tapShift(_ host: FakeHost) {
        host.modifiers(ModifierChange(key: .modifier(.shift, .left), modifiers: [.shift, .leftShift], timestamp: 100))
        host.modifiers(ModifierChange(key: .modifier(.shift, .left), modifiers: [], timestamp: 100.1))
    }

    @Test func theFieldsTextChoosesItsLanguageOnceItIsKnownToBeNoPasswordField() async {
        await withInterfaceLanguage("en") {
            let host = host(passwordField: nil)
            #expect(host.conversationReads.isEmpty, "not before the password field is told")
            host.send(.passwordField(false, focus: host.session.fieldSession))
            #expect(host.conversationReads.map(\.parts) == [[.title, .text, .messages]])
            #expect(host.composer.inputLanguage == .chinese)
            answer(host, before: "Thanks, see you at the standup tomorrow")
            #expect(host.composer.inputLanguage == .english)
            // Shown as a tap of Shift shows it.
            #expect(host.panel?.detail == host.composer.messages.mode(.english) || host.noticeAlone == host.composer.messages.mode(.english))
        }
    }

    @Test func notWherePasswordsTerminalsOrOneInputAre() async {
        await withInterfaceLanguage("en") {
            let password = host(passwordField: true)
            #expect(password.conversationReads.isEmpty)
            let terminal = host(app: "com.apple.Terminal", terminal: true)
            #expect(terminal.conversationReads.isEmpty)
            let remote = host(app: "com.microsoft.rdc.macos")
            #expect(remote.conversationReads.isEmpty)
            var one = Self.settings
            one.setOrder([Language.chinese])
            #expect(host(one).conversationReads.isEmpty)
            // Unknown (no Accessibility): only the title is asked for.
            let unknown = host(passwordField: nil)
            unknown.send(.passwordField(nil, focus: unknown.session.fieldSession))
            #expect(unknown.conversationReads.map(\.parts) == [[.title]])
        }
    }

    @Test func anAnswerAfterTextWentInOrWhileComposingChangesNothing() async {
        await withInterfaceLanguage("en") {
            let typed = host()
            typed.type("nihao ")
            answer(typed, before: "Thanks, see you at the standup tomorrow")
            #expect(typed.composer.inputLanguage == .chinese)
            let composing = host()
            composing.type("ni")
            answer(composing, before: "Thanks, see you at the standup tomorrow")
            #expect(composing.composer.inputLanguage == .chinese && composing.composer.isComposing)
            // An answer for a field left since is dropped.
            let left = host()
            let focus = left.session.fieldSession
            left.send(.blur)
            left.send(.conversation(ConversationRead(title: "t", before: "Thanks, see you at the standup"), focus: focus))
            #expect(left.composer.inputLanguage == .chinese)
        }
    }

    @Test func theConversationRemembersWhatItWasTypedInAndAShiftSwitchThereWins() async {
        await withInterfaceLanguage("en") {
            let learned = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
            let first = host(learned: learned)
            answer(first)
            #expect(first.composer.inputLanguage == .chinese, "nothing to go by")
            tapShift(first)
            #expect(first.composer.inputLanguage == .english)
            let key = AutoLanguage.conversationKey(app: Self.slack, title: "general - Acme")
            #expect(learned.conversationLanguage(key) == .english, "the switch is kept at once")
            // The same conversation again: it starts in English.
            let again = host(learned: learned)
            answer(again)
            #expect(again.composer.inputLanguage == .english)
            // Another conversation: the app's starting input.
            let other = host(learned: learned)
            answer(other, title: "random - Acme")
            #expect(other.composer.inputLanguage == .chinese)
            // Text put in keeps the language it went in in.
            other.type("nihao ")
            #expect(learned.conversationLanguage(AutoLanguage.conversationKey(app: Self.slack, title: "random - Acme")) == .chinese)
        }
    }

    @Test func anAutomaticSwitchTeachesTheAppNothing() async {
        await withInterfaceLanguage("en") {
            let learned = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
            for _ in 0..<3 {
                let field = host(learned: learned)
                answer(field, before: "Thanks, see you at the standup tomorrow")
                #expect(field.composer.inputLanguage == .english)
                field.type("ok ")
                field.send(.blur)
            }
            #expect(learned.startingInput(in: Self.slack) == nil)
        }
    }

    @Test func anotherConversationInTheSameFieldIsNoticedAfterAClick() async throws {
        try await withInterfaceLanguage("en") {
            let learned = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
            learned.conversationTyped(try #require(AutoLanguage.conversationKey(app: Self.slack, title: "english-team - Acme")), in: .english)
            let host = host(learned: learned)
            answer(host)
            #expect(host.composer.inputLanguage == .chinese)
            tapShift(host)
            tapShift(host)  // the user's: wins in this conversation
            host.send(.pointerDown)
            host.fireTimers { if case .autoLanguage = $0 { true } else { false } }
            #expect(host.conversationReads.count == 2, "read again after the click")
            // Still the same conversation: nothing changes.
            answer(host)
            #expect(host.composer.inputLanguage == .chinese)
            // Another one, the field empty: decided again, the user's switch was the other conversation's.
            host.send(.pointerDown)
            host.fireTimers { if case .autoLanguage = $0 { true } else { false } }
            answer(host, title: "english-team - Acme", before: "")
            #expect(host.composer.inputLanguage == .english)
            // Not while text is in the field.
            host.send(.pointerDown)
            host.fireTimers { if case .autoLanguage = $0 { true } else { false } }
            answer(host, title: "general - Acme", before: "half a sentence")
            #expect(host.composer.inputLanguage == .english)
        }
    }

    @Test func theConversationsNameKeepsChatsWithOneTitleApart() async throws {
        try await withInterfaceLanguage("en") {
            let learned = LearnedStore(file: nil, autocomplete: AutocompleteStore(), temperature: TemperatureSupport(file: nil))
            learned.conversationTyped(try #require(AutoLanguage.conversationKey(app: Self.slack, title: "Chat", name: "Alice")), in: .english)
            let alice = host(learned: learned)
            alice.send(.conversation(ConversationRead(title: "Chat", name: "Alice", before: ""), focus: alice.session.fieldSession))
            #expect(alice.composer.inputLanguage == .english)
            let bob = host(learned: learned)
            bob.send(.conversation(ConversationRead(title: "Chat", name: "Bob", before: ""), focus: bob.session.fieldSession))
            #expect(bob.composer.inputLanguage == .chinese, "another chat in the same window")
        }
    }

    @Test func aNewFieldStartsInItsAppsInputAgainAfterAnAutomaticSwitch() async {
        await withInterfaceLanguage("en") {
            let host = host()
            answer(host, before: "Thanks, see you at the standup tomorrow")
            #expect(host.composer.inputLanguage == .english)
            host.send(.blur)
            host.focus()
            #expect(host.composer.inputLanguage == .chinese)
        }
    }

    // MARK: English words in the Chinese input

    @Test func anEnglishWordAfterLatinTextGoesInAfterASpace() async {
        await withInterfaceLanguage("en") {
            let host = host()
            answer(host, before: "")
            host.type("nihao ")
            host.type("hello ")
            #expect(host.document == "你好hello", "after Chinese: no space")
            host.composer.setInputMode(.english)
            host.type(" ok")
            host.composer.setInputMode(.chinese)
            host.session.followBefore()
            host.type("hello ")
            #expect(host.document == "你好hello ok hello")
            // After an English word and a space, letters that are pinyin too offer the English word first.
            host.press(FakeHost.space)
            host.type("can")
            #expect(host.composer.engineState.candidates.first?.text == "can", "\(host.composer.engineState.candidates)")
        }
    }
}
