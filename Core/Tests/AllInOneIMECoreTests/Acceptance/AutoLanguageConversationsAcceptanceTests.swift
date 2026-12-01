import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance tests for the owner's decisions of 2026-12-01 on the auto language trial's conversations
// (0.7.7), written from the decisions' text only:
//
// D4. A conversation's language is remembered only where the conversation can be told: inside a web page (the page's
//     title) or where the shell found the chat's name. In a native app whose window title is fixed and no chat name was
//     found, nothing is remembered or recalled; the messages above the field, then the app's start, decide. A title's
//     unread counter makes no other conversation. The chat's name found or missed between two reads of the same title
//     is the same conversation.
// D5. A field in a toolbar (an address bar, a search field) has no conversation.
// D6. After the conversation changes in the same field, a late answer is applied only if the field is empty and nothing
//     was typed since the read was asked.
// D7. Backspace and plain arrow keys do not cause the conversation to be read again; clicks, Return and shortcuts the
//     app took still do.
// D8. Conversation keys are salted per install; without the salt nothing is remembered. Nothing is read in password
//     managers.
//
// The rig (AutoLanguageRig.swift) plays the shell, as in AutoLanguageAcceptanceTests.swift.
//
// Not reachable from the core's test doubles (the shell's part; a scripted run on a real Mac shows it): how the shell
// tells a web page's title from a native window's (`ConversationRead.titleIsSpecific`) and a toolbar's field from a
// page's (`inToolbar`) in a real app; where the salt is kept (the keychain) and that it is a new one per install; that
// the remembered keys in learned.json can't be matched to a title without the salt (the file isn't written here).

private typealias Apps = AutoLanguageApps
private typealias Messages = AutoLanguageMessages
private typealias LanguageRig = AutoLanguageRig

private extension FakeHost {
    var language: Language { composer.inputLanguage }
}

private enum Keys {
    static let backspace = KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}")
    static let left = KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}")
    static let optionDown = KeyEvent(keyCode: VirtualKey.down, characters: "\u{F701}", modifiers: .option)
    static let commandK = KeyEvent(keyCode: 0x28, characters: "k", charactersIgnoringModifiers: "k", modifiers: .command)
}

@Suite("Auto language: conversations (the owner's decisions of 2026-12-01, D4–D8)")
struct AutoLanguageConversationsAcceptanceTests {
    /// The user switches to `language` with Shift in a field of `app` whose conversation the shell read as given, and
    /// types there: what a conversation is remembered by, where it is.
    private func typed(_ rig: LanguageRig, in language: Language, app: String = Apps.chat, title: String,
                       name: String? = nil, specific: Bool = false, toolbar: Bool = false) {
        let field = rig.field(app: app)
        rig.answer(field, title: title, name: name, specific: specific, toolbar: toolbar)
        if field.language != language { rig.shiftTap(field) }
        field.type(language == .chinese ? "nihao " : "ok ")
        #expect(field.language == language, "\(title)")
    }

    // MARK: D4 — remembered only where the conversation can be told

    @Test func aNativeAppsFixedWindowTitleWithNoChatNameRemembersNothing() {
        let rig = LanguageRig(start: .english)
        typed(rig, in: .chinese, app: Apps.messenger, title: "Messenger")
        // The messages above the field decide.
        let next = rig.field(app: Apps.messenger)
        #expect(rig.answer(next, title: "Messenger", messages: Messages.english))
        #expect(next.language == .english, "nothing remembered by a title that may be every chat's")
        let chinese = rig.field(app: Apps.messenger)
        #expect(rig.answer(chinese, title: "Messenger", messages: Messages.chinese))
        #expect(chinese.language == .chinese, "the messages above the field")
        // Then the app's start.
        let none = rig.field(app: Apps.messenger)
        #expect(rig.answer(none, title: "Messenger", messages: nil))
        #expect(none.language == .english, "the app's starting input")
    }

    @Test func whatWasRememberedIsNotRecalledByATitleThatDoesNotTellTheConversation() {
        let rig = LanguageRig(start: .english)
        typed(rig, in: .chinese, title: "Chat", specific: true)
        let native = rig.field()
        #expect(rig.answer(native, title: "Chat", messages: nil))  // a native window's title this time
        #expect(native.language == .english, "nothing recalled")
        let page = rig.field()
        #expect(rig.answer(page, title: "Chat", messages: nil, specific: true))
        #expect(page.language == .chinese, "the page's conversation is still remembered")
    }

    @Test func aWebPagesTitleOrAChatNameFoundRemembersTheConversation() {
        let rig = LanguageRig(start: .english)
        typed(rig, in: .chinese, title: "Design review - Acme", specific: true)
        typed(rig, in: .chinese, app: Apps.messenger, title: "Messenger", name: "王芳")
        let page = rig.field()
        #expect(rig.answer(page, title: "Design review - Acme", messages: Messages.english, specific: true))
        #expect(page.language == .chinese, "inside a web page")
        let chat = rig.field(app: Apps.messenger)
        #expect(rig.answer(chat, title: "Messenger", name: "王芳", messages: Messages.english))
        #expect(chat.language == .chinese, "the chat's name was found")
        let other = rig.field(app: Apps.messenger)
        #expect(rig.answer(other, title: "Messenger", name: "Tom", messages: Messages.english))
        #expect(other.language == .english, "another chat of the same window title")
    }

    @Test(arguments: ["(3) Design review - Acme", "[2] Design review - Acme", "(99+) Design review - Acme"])
    func aTitlesUnreadCounterDoesNotMakeAnotherConversation(_ counted: String) {
        let rig = LanguageRig(start: .english)
        typed(rig, in: .chinese, title: "Design review - Acme", specific: true)
        let field = rig.field()
        #expect(rig.answer(field, title: counted, messages: Messages.english, specific: true))
        #expect(field.language == .chinese, "the conversation remembered without the counter")
        // And the other way: typed in with the counter up, recalled without it.
        let other = LanguageRig(start: .english)
        typed(other, in: .chinese, title: counted, specific: true)
        let plain = other.field()
        #expect(other.answer(plain, title: "Design review - Acme", messages: Messages.english, specific: true))
        #expect(plain.language == .chinese)
    }

    @Test func aCounterComingUpInTheSameFieldIsTheSameConversation() {
        let rig = LanguageRig(start: .english)
        let field = rig.field()
        #expect(rig.answer(field, title: "WhatsApp", name: "Tom", messages: Messages.chinese))
        #expect(field.language == .chinese)
        rig.shiftTap(field)  // the user's own switch, which holds in this conversation
        #expect(rig.after(field, click: true) == 2, "a click has the conversation read again")
        rig.answer(field, title: "(3) WhatsApp", name: "Tom", messages: Messages.chinese)
        #expect(field.language == .english, "the same conversation: the user's switch stands")
    }

    /// A counter in the middle of the title, as a mail page's ("Inbox (3) - someone - Gmail"): one more unread is not
    /// another conversation.
    @Test(arguments: [["Inbox (3) - someone - Gmail", "Inbox (4) - someone - Gmail"],
                      ["Inbox (4) - someone - Gmail", "Inbox (3) - someone - Gmail"],
                      ["Inbox (9) - someone - Gmail", "Inbox (10) - someone - Gmail"]])
    func anUnreadCounterInTheMiddleOfATitleDoesNotMakeAnotherConversation(_ titles: [String]) {
        let rig = LanguageRig(start: .english)
        typed(rig, in: .chinese, app: Apps.mail, title: titles[0], specific: true)
        let field = rig.field(app: Apps.mail)
        #expect(rig.answer(field, title: titles[1], messages: Messages.english, specific: true))
        #expect(field.language == .chinese, "the conversation remembered whatever the counter says")
        // In the same field: the counter going up while the user is there leaves their own switch standing.
        rig.shiftTap(field)
        #expect(field.language == .english)
        #expect(rig.after(field, click: true) == 2, "a click has the conversation read again")
        rig.answer(field, title: titles[0], messages: Messages.chinese, specific: true)
        #expect(field.language == .english, "the same conversation: the user's switch stands")
    }

    /// The chat's name the shell finds at the first read and at the read again of the same title.
    @Test(arguments: [["Tom", nil], [nil, "Tom"]] as [[String?]])
    func theChatNameFoundOrMissedBetweenTwoReadsOfOneTitleIsTheSameConversation(_ names: [String?]) {
        let rig = LanguageRig(start: .english)
        let field = rig.field(app: Apps.messenger)
        #expect(rig.answer(field, title: "Messenger", name: names[0], messages: Messages.chinese))
        #expect(field.language == .chinese)
        rig.shiftTap(field)  // the user's own switch, which holds in this conversation
        #expect(field.language == .english)
        #expect(rig.after(field, click: true) == 2, "a click has the conversation read again")
        rig.answer(field, title: "Messenger", name: names[1], messages: Messages.chinese)
        #expect(field.language == .english, "not another conversation: nothing is chosen again")
        // What is typed here is Tom's chat's from now on, whichever read found the name.
        field.type("ok ")
        let next = rig.field(app: Apps.messenger)
        #expect(rig.answer(next, title: "Messenger", name: "Tom", messages: Messages.chinese))
        #expect(next.language == .english, "Tom's chat was last typed in English")
    }

    // MARK: D5 — a toolbar's field has no conversation

    @Test func aFieldInAToolbarAppliesNothingFromMemoryOrMessages() {
        let rig = LanguageRig(start: .english)
        typed(rig, in: .chinese, title: "设计评审 - Acme", specific: true)
        let bar = rig.field()
        rig.answer(bar, title: "设计评审 - Acme", messages: Messages.chinese, specific: true, toolbar: true)
        #expect(bar.language == .english, "neither the page's remembered language nor its messages")
        let page = rig.field()
        #expect(rig.answer(page, title: "设计评审 - Acme", messages: nil, specific: true))
        #expect(page.language == .chinese, "the page's own field still recalls it")
    }

    @Test func whatIsTypedInAToolbarsFieldIsNotRemembered() {
        let rig = LanguageRig(start: .english)
        typed(rig, in: .chinese, title: "Design review - Acme", specific: true, toolbar: true)  // the address bar
        let page = rig.field()
        #expect(rig.answer(page, title: "Design review - Acme", messages: nil, specific: true))
        #expect(page.language == .english, "nothing remembered from the address bar")
        // Nor does it replace what the page's conversation was typed in.
        typed(rig, in: .chinese, title: "Design review - Acme", specific: true)
        typed(rig, in: .english, title: "Design review - Acme", specific: true, toolbar: true)
        let again = rig.field()
        #expect(rig.answer(again, title: "Design review - Acme", messages: nil, specific: true))
        #expect(again.language == .chinese)
    }

    // MARK: D6 — a late answer after the conversation changed

    /// What happened in the field before the answer of the read again came.
    enum Late: String, CaseIterable, Sendable {
        case fieldEmptyNothingTyped, typedSinceTheReadWasAsked, textAlreadyInTheField
    }

    @Test(arguments: Late.allCases)
    func aLateAnswerForAnotherConversationIsAppliedOnlyInAnEmptyFieldWithNothingTypedSince(_ late: Late) {
        let rig = LanguageRig(start: .chinese)
        let field = rig.field()
        #expect(rig.answer(field, title: "#launch - Acme", messages: Messages.english, specific: true))
        #expect(field.language == .english)
        if late == .textAlreadyInTheField { field.type("see you") }
        #expect(rig.after(field, click: true) == 2, "the conversation wasn't read again")  // on another channel
        if late == .typedSinceTheReadWasAsked { field.type("ok") }
        let before = [Late.fieldEmptyNothingTyped: "", .typedSinceTheReadWasAsked: "ok", .textAlreadyInTheField: "see you"]
        rig.answer(field, title: "#产品讨论 - Acme", before: before[late], messages: Messages.chinese, specific: true)
        #expect(field.language == (late == .fieldEmptyNothingTyped ? .chinese : .english), "\(late)")
    }

    /// How the conversation changes in the same field, and when the answer for the new one comes: after the user's own
    /// Shift, or only after they also typed.
    struct OwnSwitch: Sendable, CustomTestStringConvertible {
        var click: Bool
        var typedBeforeTheAnswer: Bool
        var testDescription: String {
            (click ? "a click on another channel" : "⌘K, a shortcut the app took")
                + (typedBeforeTheAnswer ? ", typed before the answer" : ", the answer before anything is typed")
        }

        static let all = [true, false].flatMap { click in
            [false, true].map { OwnSwitch(click: click, typedBeforeTheAnswer: $0) }
        }
    }

    /// The user's own Shift after the conversation changed and before the new one's answer came: it stands, and it is
    /// the NEW conversation's from then on, not the one's they left.
    @Test(arguments: OwnSwitch.all)
    func theUsersOwnSwitchBeforeTheNewConversationsAnswerStandsAndIsTheNewConversations(_ c: OwnSwitch) {
        let rig = LanguageRig(start: .english)
        typed(rig, in: .chinese, title: "#launch - Acme", specific: true)  // the old conversation: Chinese
        let field = rig.field()
        #expect(rig.answer(field, title: "#launch - Acme", messages: Messages.english, specific: true))
        #expect(field.language == .chinese, "the old conversation's language")
        // To another channel, the field still empty; its answer hasn't come yet.
        #expect(rig.after(field, click: c.click, key: c.click ? nil : Keys.commandK) == 2, "the conversation wasn't read again")
        rig.shiftTap(field)
        #expect(field.language == .english, "the user's own switch")
        if c.typedBeforeTheAnswer { field.type("ok ") }
        rig.answer(field, title: "#产品讨论 - Acme", before: c.typedBeforeTheAnswer ? "ok " : "", messages: Messages.chinese,
                   specific: true)
        #expect(field.language == .english, "the late answer switched it back")
        rig.passTime(field)
        #expect(field.language == .english, "something switched it back later")
        if !c.typedBeforeTheAnswer { field.type("ok ") }
        #expect(field.language == .english)
        // Remembered for the new conversation, whose messages say Chinese.
        let new = rig.field()
        #expect(rig.answer(new, title: "#产品讨论 - Acme", messages: Messages.chinese, specific: true))
        #expect(new.language == .english, "the new conversation doesn't have the user's choice")
        // Not for the one they left, whose messages say English: it still gives Chinese.
        let old = rig.field()
        #expect(rig.answer(old, title: "#launch - Acme", messages: Messages.english, specific: true))
        #expect(old.language == .chinese, "the user's choice went to the conversation they left")
    }

    // MARK: D7 — which keys have the conversation read again

    @Test func backspaceAndPlainArrowsDoNotHaveTheConversationReadAgain() {
        let rig = LanguageRig(start: .chinese)
        let field = rig.field()
        #expect(rig.answer(field, title: "#launch - Acme", messages: Messages.english, specific: true))
        field.type("ok")
        for key in [Keys.backspace, Keys.backspace, Keys.left, FakeHost.right, FakeHost.up, FakeHost.down, Keys.backspace] {
            #expect(rig.after(field, key: key) == 1, "read again after \(key)")
        }
    }

    @Test func clicksReturnAndShortcutsTheAppTookStillHaveItReadAgain() {
        let rig = LanguageRig(start: .chinese)
        let field = rig.field()
        #expect(rig.answer(field, title: "#launch - Acme", messages: Messages.english, specific: true))
        #expect(rig.after(field, click: true) == 2, "a click")
        rig.answer(field, title: "#launch - Acme", messages: Messages.english, specific: true)
        #expect(rig.after(field, key: FakeHost.enter) == 3, "Return")
        rig.answer(field, title: "#launch - Acme", messages: Messages.english, specific: true)
        #expect(rig.after(field, key: Keys.commandK) == 4, "⌘K")
        rig.answer(field, title: "#launch - Acme", messages: Messages.english, specific: true)
        #expect(rig.after(field, key: Keys.optionDown) == 5, "⌥↓, an arrow with a modifier: a shortcut")
    }

    // MARK: D8 — salted keys; password managers

    @Test func withoutTheInstallsSaltNothingIsRemembered() {
        let rig = LanguageRig(start: .english, salt: nil)
        typed(rig, in: .chinese, title: "Design review - Acme", specific: true)
        typed(rig, in: .chinese, app: Apps.messenger, title: "Messenger", name: "王芳")
        let page = rig.field()
        rig.answer(page, title: "Design review - Acme", messages: nil, specific: true)
        #expect(page.language == .english, "a web page's title")
        let chat = rig.field(app: Apps.messenger)
        rig.answer(chat, title: "Messenger", name: "王芳", messages: nil)
        #expect(chat.language == .english, "a chat's name")
    }

    /// What one install learned, read with another install's salt, recalls nothing; with its own, in a later launch, it
    /// does.
    @Test func conversationsAreKeptWithTheInstallsOwnSalt() {
        let first = LanguageRig(start: .english)
        typed(first, in: .chinese, title: "Design review - Acme", specific: true)
        let other = LanguageRig(start: .english, salt: Data(repeating: 0xA5, count: 32), learned: first.learned)
        let stranger = other.field()
        #expect(other.answer(stranger, title: "Design review - Acme", messages: nil, specific: true))
        #expect(stranger.language == .english, "another salt's keys tell nothing")
        let later = LanguageRig(start: .english, learned: first.learned)
        let field = later.field()
        #expect(later.answer(field, title: "Design review - Acme", messages: nil, specific: true))
        #expect(field.language == .chinese, "the same install, a later launch")
    }

    @Test(arguments: ["com.1password.1password", "com.bitwarden.desktop", "org.keepassxc.keepassxc", "com.apple.Passwords"])
    func nothingIsReadInAPasswordManager(_ app: String) {
        let rig = LanguageRig(start: .english)
        for passwordField in [false, nil] as [Bool?] {  // a plain field there, and one the shell can't tell
            let field = rig.field(app: app, passwordField: passwordField)
            #expect(field.conversationReads.isEmpty, "\(field.conversationReads)")
            field.send(.pointerDown)
            field.type("ok")
            field.press(FakeHost.enter)
            rig.passTime(field)
            #expect(field.conversationReads.isEmpty, "read after a click or Return: \(field.conversationReads)")
            #expect(field.language == .english)
        }
    }
}
