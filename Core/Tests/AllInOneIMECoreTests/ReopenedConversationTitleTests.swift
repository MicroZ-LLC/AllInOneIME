import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Written from the spec by a separate agent (AGENTS.md rules 11, 20). Reproduces a bug seen on the owner's iMac (release
// candidate 0.7.8, aio-notes/layout078/LAYOUT-REVIEW.md issue 4, onscreen078/results-rc10.md): with @question going to
// the input method's Kiro CLI session, a saved conversation picked again from the recent questions had the title
// "Kiro · Round 1" and the button "↗ Continue in Claude Code": two agents named. The title comes from the session set
// now (`PanelPresenter.chatTitle`), not from who answered the saved conversation; the button goes on in the provider's
// maker (`Composer.continueTarget`: a saved conversation is never handed to the session). Spec: a reopened saved
// conversation's title doesn't name the session's agent as its answerer where the button continues elsewhere; it
// describes the saved conversation (e.g. "Saved", or the answerer recorded), consistent with the button. A live
// conversation the session answers keeps naming it in its title.
struct ReopenedConversationTitleTests {
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let en = PanelPresenter(config: .default, language: "en")

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(ch == " " ? spaceKey : k(String(ch))) }
    }

    /// A field whose @question goes to `agent`'s session.
    func field(_ agent: SessionAgent) -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.questionSession = true
        c.questionSessionAgent = agent
        c.setInputMode(.english)
        return c
    }

    /// The recent questions' first picked again: a saved conversation, with `agent`'s session set.
    func reopened(_ agent: SessionAgent) throws -> Composer {
        let c = field(agent)
        var history = QuestionHistory()
        history.record(QuestionHistory.Entry(question: "what is 4 plus 5", answer: "9", date: Date(timeIntervalSince1970: 1)))
        c.questionHistory = history
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        _ = c.handleKeyDown(k("1"))
        try #require(c.showsSavedAnswer && c.isQuestionChat && c.phase == .choosing, "the premise: the saved conversation shown")
        return c
    }

    @Test func reopenedWithKiroSet_theTitleDoesNotNameKiroWhileTheButtonGoesElsewhere() throws {
        let c = try reopened(.kiro)
        let chat = try #require(en.model(for: c).chat)
        let button = try #require(chat.continueButton, "the premise: the button shown")
        try #require(!button.label.contains("Kiro"), "the premise: the button goes elsewhere: \(button.label)")
        #expect(!chat.title.contains("Kiro"), "title \"\(chat.title)\", button \"\(button.label)\": two agents named")
    }

    /// Whatever session is set: an agent the title names is the one the button names.
    @Test(arguments: SessionAgent.allCases)
    func reopened_titleAndButtonNameTheSameAgent(_ agent: SessionAgent) throws {
        let c = try reopened(agent)
        let chat = try #require(en.model(for: c).chat)
        let button = try #require(chat.continueButton, "the premise: the button shown")
        for named in SessionAgent.allCases where chat.title.contains(named.shortName) {
            #expect(button.label.contains(named.shortName),
                    "\(agent) set: title \"\(chat.title)\" names \(named.shortName), button \"\(button.label)\" doesn't")
        }
    }

    // MARK: - Pinned: a live conversation the session answers is still titled by it

    @Test func liveKiroConversation_stillTitledKiro() throws {
        let c = field(.kiro)
        c.remembersQuestions = false
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type("what is 4 plus 5", c)
        _ = c.handleKeyDown(enterKey)
        _ = c.receive(ConversionResult(versions: [CandidateLine("9")]), isFinal: true, id: 1)
        try #require(c.isQuestionChat && !c.showsSavedAnswer && c.phase == .choosing, "the premise: a live conversation")
        let chat = try #require(en.model(for: c).chat)
        #expect(chat.title.hasPrefix("Kiro"), "\(chat.title)")
    }
}
