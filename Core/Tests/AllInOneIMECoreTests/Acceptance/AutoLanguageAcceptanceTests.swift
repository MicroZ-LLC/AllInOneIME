import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for the auto language trial (0.7.6/auto-language, proposed for release-0.7.7), written
// from the spec only (A1–A9; the owner's words: the user should not have to switch the input language, the input method
// decides from the app's chat context).
//
// The Mac shell reads the window's title, the chat's name, the field's text before the caret and the messages above the
// field with Accessibility, off the main thread; that can't run here. The rig plays the shell: it says whether a field
// that took the focus is a password field (`SessionEvent.passwordField`), and answers each read of the conversation the
// session asks for (`SessionOutput.readConversation`) with what the shell would have read (`SessionEvent.conversation`),
// only the parts asked for. Each text field is a session of its own; the fields of one rig share what is learned on the
// device, as the fields of one launch do.
//
// Not reachable from the core's test doubles (the shell's part, which only a scripted run on a real Mac can show): which
// element of a real app's window is the chat's name and which are the messages above the field (Slack, WhatsApp, a
// browser), and that WeChat tells Accessibility nothing of its chats.
//
// The owner's decisions for 0.7.7 (2026-12-01) changed some of it; each edit names its decision (D3, D4). The rig is in
// AutoLanguageRig.swift now, shared with the tests of the conversations' decisions (D4–D8),
// AutoLanguageConversationsAcceptanceTests.swift.

private typealias Apps = AutoLanguageApps
private typealias Messages = AutoLanguageMessages
private typealias LanguageRig = AutoLanguageRig

private extension FakeHost {
    var language: Language { composer.inputLanguage }
    /// The candidates the panel shows, in order.
    var candidateRows: [String] { panel?.rows.map(\.text) ?? [] }
}

/// A field's text, the language it should give (nil: none), for A2.
struct AutoLanguageScriptCase: Sendable, CustomTestStringConvertible {
    var text: String
    var language: Language?
    var testDescription: String { text }
}

@Suite("Auto language (A1–A9)")
struct AutoLanguageAcceptanceTests {
    // MARK: A1 — the order: the text before the caret, the language last typed in the conversation, its messages

    @Test func theTextAlreadyBeforeTheCaretChoosesTheLanguageFirst() {
        // D4: a language is remembered only where the title tells the conversation: a web page's here (`specific`).
        let rig = LanguageRig(start: .english)
        let earlier = rig.field()
        rig.answer(earlier, title: "Design review - Acme", specific: true)
        earlier.type("ok")  // typed in English in this conversation
        let field = rig.field()
        #expect(rig.answer(field, title: "Design review - Acme", before: "明天下午三点开会，", messages: Messages.english,
                           specific: true), "no read of the conversation was asked")
        #expect(field.language == .chinese, "the Chinese draft before the caret comes first")
        // Without a draft, what was typed there before (English) still comes before the Chinese messages.
        let empty = rig.field()
        #expect(rig.answer(empty, title: "Design review - Acme", before: "", messages: Messages.chinese, specific: true))
        #expect(empty.language == .english, "the conversation was last typed in English")
    }

    @Test func theLanguageLastTypedInTheConversationComesBeforeItsMessages() {
        let rig = LanguageRig(start: .english)
        // D4: remembered by a title that tells the conversation, a web page's (`specific`).
        let earlier = rig.field()
        rig.answer(earlier, title: "Design review - Acme", specific: true)
        rig.shiftTap(earlier)
        earlier.type("nihao ")  // 你好, typed in Chinese in this conversation
        #expect(earlier.document == "你好", "\(earlier.document)")
        let field = rig.field()
        #expect(rig.answer(field, title: "Design review - Acme", messages: Messages.english, specific: true))
        #expect(field.language == .chinese, "the conversation was last typed in Chinese")
    }

    @Test(arguments: [Language.english, .chinese])
    func theConversationsLastMessagesChooseWhenNothingElseDoes(_ start: Language) {
        let rig = LanguageRig(start: start)
        let field = rig.field()
        let messages = start == .english ? Messages.chinese : Messages.english
        #expect(rig.answer(field, title: "Weekend plans", messages: messages))
        #expect(field.language == (start == .english ? .chinese : .english))
    }

    @Test func withNothingToGoByAFieldStartsInItsAppsStartingInputAsBefore() {
        let rig = LanguageRig(start: .chinese)
        rig.world.config.changeProfile(for: Apps.mail) { $0.startingInput = .language(.english) }
        let mail = rig.field(app: Apps.mail)
        #expect(rig.answer(mail, title: "Inbox", messages: nil))
        #expect(mail.language == .english, "the app's own starting input")
        let chat = rig.field()
        #expect(rig.answer(chat, title: "Lunch", messages: nil))
        #expect(chat.language == .chinese, "the default input")
    }

    // MARK: A2 — a text's language is its dominant script

    static let dominant = [
        AutoLanguageScriptCase(text: "我们下周一再讨论这个 PR 吧", language: .chinese),
        AutoLanguageScriptCase(text: "明天的会改到下午三点", language: .chinese),
        AutoLanguageScriptCase(text: "Can you review the patch before lunch? 谢谢", language: .english),
        AutoLanguageScriptCase(text: "Sounds good, see you there", language: .english),
    ]

    @Test(arguments: dominant)
    func aTextIsInTheLanguageOfItsDominantScript(_ c: AutoLanguageScriptCase) throws {
        let expected = try #require(c.language)
        let rig = LanguageRig(start: expected == .chinese ? .english : .chinese)
        let field = rig.field()
        #expect(rig.answer(field, title: "Notes", before: c.text))
        #expect(field.language == expected)
    }

    static let noAnswer = [
        AutoLanguageScriptCase(text: "x", language: nil),  // too little
        AutoLanguageScriptCase(text: "早上 good morning", language: nil),  // a tie: two Han characters, two Latin words
        AutoLanguageScriptCase(text: "if (count > 0) { return items[0]; }", language: nil),  // code
        AutoLanguageScriptCase(text: "https://github.com/example/project/pull/42 www.example.com/docs", language: nil),
        AutoLanguageScriptCase(text: "~/Documents/notes/todo.md /usr/local/bin/swift", language: nil),  // paths
    ]

    /// Whichever language the field starts in, it stays in it: the text tells none.
    @Test(arguments: noAnswer)
    func tooLittleTextATieCodeWebAddressesAndPathsGiveNoAnswer(_ c: AutoLanguageScriptCase) {
        for start in [Language.chinese, .english] {
            let rig = LanguageRig(start: start)
            let field = rig.field()
            #expect(rig.answer(field, title: "Notes", before: c.text, messages: c.text))
            #expect(field.language == start, "started in \(start)")
        }
    }

    // MARK: A3 — times, dates and senders' names over the messages don't count

    @Test func shortEnglishMessagesUnderChineseInterfaceTimestampsAreEnglish() {
        let rig = LanguageRig(start: .chinese)
        let field = rig.field()
        let messages = "今天\n下午 2:23\nok\n下午 2:24\nsounds good\n下午 2:25\nsee you"
        #expect(rig.answer(field, title: "Weekend plans", messages: messages))
        #expect(field.language == .english)
    }

    @Test func chineseMessagesUnderEnglishSenderNamesAreChinese() {
        let rig = LanguageRig(start: .english)
        let field = rig.field()
        let messages = "Yesterday\nAlice Smith\n好的\n10:02 AM\nWang Fang\n收到\n10:05 AM\nAlice Smith\n嗯\nWang Fang\n明天见"
        #expect(rig.answer(field, title: "Project chat", messages: messages))
        #expect(field.language == .chinese)
    }
}

// MARK: - A4–A6: conversations

extension AutoLanguageAcceptanceTests {
    /// The user switches with Shift in the chat `name` of a window titled "Messenger", whose messages say the other
    /// language, so that what is remembered can be told apart from what the messages give.
    private func switchedInChat(_ rig: LanguageRig, name: String, messages: String, to language: Language) {
        let field = rig.field(app: Apps.messenger)
        rig.answer(field, title: "Messenger", name: name, messages: messages)
        if field.language != language { rig.shiftTap(field) }
        #expect(field.language == language, "\(name)")
    }

    @Test func twoChatsWithTheSameWindowTitleAndDifferentNamesRememberDifferentLanguages() {
        let rig = LanguageRig(start: .chinese)
        switchedInChat(rig, name: "王芳", messages: Messages.english, to: .chinese)
        switchedInChat(rig, name: "Tom", messages: Messages.chinese, to: .english)
        let wang = rig.field(app: Apps.messenger)
        #expect(rig.answer(wang, title: "Messenger", name: "王芳", messages: Messages.english))
        #expect(wang.language == .chinese, "王芳's chat was last typed in Chinese")
        let tom = rig.field(app: Apps.messenger)
        #expect(rig.answer(tom, title: "Messenger", name: "Tom", messages: Messages.chinese))
        #expect(tom.language == .english, "Tom's chat was last typed in English")
    }

    @Test func anotherAppOrAnotherWindowTitleIsAnotherConversation() {
        let rig = LanguageRig(start: .english)
        // D4: the titles are a web page's (`specific`), which tell the conversation.
        let general = rig.field()
        rig.answer(general, title: "#general - Acme", specific: true)
        rig.shiftTap(general)  // Chinese in Acme's #general
        let random = rig.field()
        #expect(rig.answer(random, title: "#random - Acme", specific: true))
        #expect(random.language == .english, "another window title")
        let elsewhere = rig.field(app: Apps.messenger)
        #expect(rig.answer(elsewhere, title: "#general - Acme", specific: true))
        #expect(elsewhere.language == .english, "the same title in another app")
        let again = rig.field()
        #expect(rig.answer(again, title: "#general - Acme", specific: true))
        #expect(again.language == .chinese)
    }

    @Test func aReadThatComesAfterTheUserTypedChangesNothing() {
        let rig = LanguageRig(start: .english)
        let field = rig.field()
        field.type("hi")
        #expect(rig.answer(field, title: "Weekend plans", messages: Messages.chinese))
        #expect(field.language == .english, "the user typed before the answer came")
    }

    @Test func afterTheUsersOwnShiftNothingAutomaticChangesItInThatConversation() {
        let rig = LanguageRig(start: .english)
        // D4: a web page's title (`specific`), so that the user's switch is remembered for the conversation.
        let field = rig.field()
        #expect(rig.answer(field, title: "设计评审 - Acme", messages: Messages.chinese, specific: true))
        #expect(field.language == .chinese, "chosen from the messages")
        rig.shiftTap(field)
        #expect(field.language == .english, "the user's own switch")
        // A click in the same conversation, then Return sending a message there: it is read again, the same.
        field.send(.pointerDown)
        rig.passTime(field)
        rig.answer(field, title: "设计评审 - Acme", messages: Messages.chinese, specific: true)
        #expect(field.language == .english)
        field.type("ok")
        field.press(FakeHost.enter)
        rig.passTime(field)
        rig.answer(field, title: "设计评审 - Acme", messages: Messages.chinese, specific: true)
        #expect(field.language == .english)
        // Next time in this conversation: what the user switched to.
        let next = rig.field()
        #expect(rig.answer(next, title: "设计评审 - Acme", messages: Messages.chinese, specific: true))
        #expect(next.language == .english, "the conversation is remembered by the user's switch")
    }

    /// How the user goes to another channel with the field still empty: a click on it, or a key the app takes (⌥↓).
    enum ChannelChange: String, CaseIterable, Sendable {
        case click, keyTheAppTakes
    }

    @Test(arguments: ChannelChange.allCases)
    func anotherChannelInTheSameEmptyFieldChoosesTheLanguageAgain(_ change: ChannelChange) {
        let rig = LanguageRig(start: .chinese)
        let field = rig.field()
        #expect(rig.answer(field, title: "#launch - Acme", messages: Messages.english))
        #expect(field.language == .english)
        switch change {
        case .click: field.send(.pointerDown)
        case .keyTheAppTakes: field.press(KeyEvent(keyCode: VirtualKey.down, characters: "\u{F701}", modifiers: .option))
        }
        rig.passTime(field)
        #expect(field.conversationReads.count >= 2, "the conversation wasn't read again")
        rig.answer(field, title: "#产品讨论 - Acme", messages: Messages.chinese)
        #expect(field.language == .chinese, "chosen again for the new channel")
    }
}

// MARK: - A7: where it never happens; A8: WeChat

extension AutoLanguageAcceptanceTests {
    enum NeverHere: String, CaseIterable, Sendable {
        case passwordField, secureInput, terminal, oneInputLanguage
    }

    @Test(arguments: NeverHere.allCases)
    func theLanguageIsNeverChosenAutomatically(_ place: NeverHere) {
        let rig = LanguageRig(start: .english, languages: place == .oneInputLanguage ? [.english] : [.chinese, .english])
        rig.world.secureInput = place == .secureInput
        let field = place == .terminal ? rig.field(app: Apps.terminal, terminal: true)
            : rig.field(passwordField: place == .passwordField)
        // Whatever the session asks of the shell there, the answer says Chinese every way it can.
        rig.answer(field, title: "设计评审", before: "我们明天再讨论这个问题", messages: Messages.chinese)
        #expect(field.language == .english)
    }

    @Test func weChatStartsInChineseWhateverTheDefaultInput() {
        let rig = LanguageRig(start: .english)
        let field = rig.field(app: Apps.weChat, passwordField: nil)
        #expect(field.language == .chinese)
        #expect(rig.field(app: Apps.chat).language == .english, "another app starts in the default input")
    }

    @Test func weChatsOwnStartingInputInSettingsComesFirst() {
        let rig = LanguageRig(start: .chinese)
        rig.world.config.changeProfile(for: Apps.weChat) { $0.startingInput = .language(.english) }
        #expect(rig.field(app: Apps.weChat, passwordField: nil).language == .english)
    }

    @Test func aStartingInputLearnedInWeChatComesFirst() {
        let rig = LanguageRig(start: .english)
        for _ in 0..<2 {  // corrected to English before typing, twice in a row: WeChat learns it
            let field = rig.field(app: Apps.weChat, passwordField: nil)
            rig.shiftTap(field)
            field.type("ok")
        }
        #expect(rig.field(app: Apps.weChat, passwordField: nil).language == .english)
    }

    @Test func switchingToEnglishOnceInWeChatDoesNotCarryToTheNextField() {
        let rig = LanguageRig(start: .english)
        let field = rig.field(app: Apps.weChat, passwordField: nil)
        rig.answer(field, title: "WeChat")  // whatever the shell is asked there: the window's title is the app's
        rig.shiftTap(field)
        field.type("ok thanks")
        #expect(field.language == .english)
        let next = rig.field(app: Apps.weChat, passwordField: nil)
        rig.answer(next, title: "WeChat")
        #expect(next.language == .chinese, "nothing remembered per conversation in WeChat")
    }
}

// MARK: - A9: English words in the Chinese input (full pinyin)

extension AutoLanguageAcceptanceTests {
    static let englishWords = ["hello", "github", "kubectl", "can", "he", "long", "hen", "bug", "thanks", "ok"]

    /// librime's page as rime-ice lays it out: for letters that are no pinyin, a Chinese partial match before the English
    /// word; for pinyin, its characters.
    static func pinyinEngine() -> FakeEngine {
        let engine = FakeEngine()
        engine.dictionary["hello"] = ["和了咯", "hello"]
        engine.dictionary["github"] = ["个体", "github"]
        engine.dictionary["kubectl"] = ["酷不", "kubectl"]
        engine.dictionary["can"] = ["参", "残", "惨"]
        engine.dictionary["he"] = ["和", "合", "河"]
        engine.dictionary["long"] = ["龙", "隆", "笼"]
        engine.dictionary["hen"] = ["很", "恨", "狠"]  // D3: the owner's example
        return engine
    }

    @Test(arguments: ["hello", "github", "kubectl"])
    func lettersThatAreAnEnglishWordAndNoPinyinOfferTheWordFirst(_ word: String) {
        let rig = LanguageRig(start: .chinese, englishWords: Self.englishWords)
        let field = rig.field(engine: Self.pinyinEngine())
        rig.answer(field, title: "Notes")
        field.type(word)
        #expect(field.candidateRows.first == word, "\(field.candidateRows)")
        field.press(FakeHost.space)
        #expect(field.document == word)
    }

    @Test(arguments: ["can", "he", "long"])
    func pinyinLettersWithNothingEnglishBeforeStayChineseFirst(_ word: String) {
        let rig = LanguageRig(start: .chinese, englishWords: Self.englishWords)
        let field = rig.field(engine: Self.pinyinEngine())
        rig.answer(field, title: "Notes")
        field.type(word)
        #expect(field.candidateRows.first?.allSatisfy(\.isASCII) == false, "\(field.candidateRows)")
    }

    @Test(arguments: ["can", "he", "long"])
    func afterAnEnglishWordTypedAndASpaceLettersThatArePinyinTooOfferTheEnglishWordFirst(_ word: String) {
        let rig = LanguageRig(start: .english, englishWords: Self.englishWords)
        let field = rig.field(engine: Self.pinyinEngine())
        rig.answer(field, title: "Notes")
        field.type("thanks ")
        rig.shiftTap(field)
        #expect(field.language == .chinese)
        field.type(word)
        #expect(field.candidateRows.first == word, "\(field.candidateRows)")
        field.press(FakeHost.space)
        #expect(field.document == "thanks " + word)
    }

    // D3 (the owner, 2026-12-01): English first only with no Han character in the text right before (about the last 40
    // characters). This test had "我们这周都用 GitHub " before the caret and expected the English word first; that text
    // is now a case of `withAHanCharacterRightBeforeThePinyinLettersStayChineseFirst`.
    @Test(arguments: ["can", "he", "long"])
    func afterAnEnglishWordAndASpaceAlreadyInTheFieldThePinyinLettersOfferTheEnglishWordFirst(_ word: String) {
        let rig = LanguageRig(start: .chinese, englishWords: Self.englishWords)
        let field = rig.field(engine: Self.pinyinEngine())
        #expect(rig.answer(field, title: "Notes", before: "I "))  // too little to choose English for the field
        #expect(field.language == .chinese)
        field.type(word)
        #expect(field.candidateRows.first == word, "\(field.candidateRows)")
    }

    /// D3: text before the caret that ends in an English word and a space, with a Han character right before, and the
    /// letters typed next ("这个 bug " then `hen` gives 很).
    static let hanRightBefore = [
        ("这个 bug ", "hen"), ("我们这周都用 GitHub ", "can"), ("我们这周都用 GitHub ", "he"), ("明天 review ", "long"),
    ]

    @Test(arguments: hanRightBefore)
    func withAHanCharacterRightBeforeThePinyinLettersStayChineseFirst(_ before: String, _ letters: String) {
        let rig = LanguageRig(start: .chinese, englishWords: Self.englishWords)
        let field = rig.field(engine: Self.pinyinEngine())
        #expect(rig.answer(field, title: "Notes", before: before))
        #expect(field.language == .chinese)
        field.type(letters)
        #expect(field.candidateRows.first?.allSatisfy(\.isASCII) == false, "\(field.candidateRows)")
        if letters == "hen" { #expect(field.candidateRows.first == "很", "\(field.candidateRows)") }
    }

    /// D3: the same typed in this field: 你好 in Chinese, "bug " in English, then `hen` in the Chinese input.
    @Test func afterChineseAndAnEnglishWordTypedHereThePinyinLettersStayChineseFirst() {
        let rig = LanguageRig(start: .chinese, englishWords: Self.englishWords)
        let field = rig.field(engine: Self.pinyinEngine())
        rig.answer(field, title: "Notes")
        field.type("nihao ")
        rig.shiftTap(field)
        field.type("bug ")
        rig.shiftTap(field)
        #expect(field.document == "你好bug " && field.language == .chinese, "\(field.document)")
        field.type("hen")
        #expect(field.candidateRows.first == "很", "\(field.candidateRows)")
    }

    /// D3: only the text right before counts (about the last 40 characters): Chinese further back than that, with
    /// English since, doesn't keep the English word from coming first. The field stays Chinese (more Han characters
    /// than English words).
    @Test(arguments: ["can", "he", "long"])
    func hanCharactersFarBeforeTheCaretDoNotKeepTheEnglishWordFromComingFirst(_ word: String) {
        let far = "我们下周一上午十点在三楼的大会议室开这个季度的产品评审会，请大家提前准备好材料。"
        let since = "Please check the release notes and the migration guide before Friday, I "  // 60 characters and more
        #expect(since.count >= 60)
        let rig = LanguageRig(start: .chinese, englishWords: Self.englishWords)
        let field = rig.field(engine: Self.pinyinEngine())
        #expect(rig.answer(field, title: "Notes", before: far + since))
        #expect(field.language == .chinese)
        field.type(word)
        #expect(field.candidateRows.first == word, "\(field.candidateRows)")
    }
}
