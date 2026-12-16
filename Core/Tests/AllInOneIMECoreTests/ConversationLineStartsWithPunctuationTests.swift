import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Reproduces a bug seen on the owner's iMac (release candidate 0.7.8, AGENTS.md rule 20): in an @question conversation,
// after an answer came in, "-" typed on the empty next-question line (to ask "-5 度是多少华氏") made the panel fall back to
// round one's draft ("question › …number only-"): the answer and the line were gone. Cause: on an empty refine line only
// a letter (or a digit while the answer comes in, or a Zhuyin initial) starts the line (Composer+RefineLine.swift).
// Spec: in a conversation, a punctuation or symbol character on the empty line starts the next question: the conversation
// stays, the line holds the character (as typed, or the engine's punctuation for it), the first round's draft is untouched.
// Unchanged: digits pick when not answering, the trigger character on the empty line, and refining an AI command's results.
struct ConversationLineStartsWithPunctuationTests {
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(ch == " " ? spaceKey : k(String(ch))) }
    }

    func answer(_ text: String) -> ConversionResult { ConversionResult(versions: [CandidateLine(text)]) }

    /// "@question number only" answered: the conversation, its next question's line empty.
    func conversation() -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.remembersQuestions = false
        c.setInputMode(.english)
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type("number only", c)
        _ = c.handleKeyDown(enterKey)
        _ = c.receive(answer("Seven."), isFinal: true, id: 1)
        #expect(c.isQuestionChat && c.phase == .choosing && c.refineText.isEmpty)
        return c
    }

    /// "@edit" results (a refinement, not a conversation), the refine line empty.
    func refinement() -> Composer {
        let selected = "First paragraph here."
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.setInputMode(.english)
        c.readSelection = { Composer.Selection(text: selected, range: 0..<selected.utf16.count) }
        _ = c.handleKeyDown(at)
        type("i", c)
        _ = c.handleKeyDown(tab)
        type("more formal", c)
        _ = c.handleKeyDown(enterKey)
        _ = c.receive(answer("The first paragraph is here."), isFinal: true, id: 1)
        #expect(c.canRefine && !c.isQuestionChat && c.refineText.isEmpty)
        return c
    }

    @Test(arguments: ["-", "(", "?", "#", "\"", "+", "$"])
    func punctuationStartsTheNextQuestion(_ mark: String) {
        let c = conversation()
        let draft = c.draft
        let rounds = c.chatRounds.count
        let effects = c.handleKeyDown(k(mark)).effects
        #expect(c.isQuestionChat, "still in the conversation")
        #expect(c.phase == .choosing && c.chatRounds.count == rounds && c.chatRounds.first?.answer == "Seven.", "the answer is still there")
        #expect(c.draft == draft, "nothing appended to the first round's draft")
        #expect(!c.refineText.isEmpty, "the line holds the character")
        #expect(effects.contains(.showPanel))
    }

    @Test func theLineAsTypedKeepsGoingAfterTheMark() {
        let c = conversation()
        let draft = c.draft
        type("-5 in F", c)
        #expect(c.isQuestionChat && c.draft == draft && c.refineText == "-5 in F")
    }

    // MARK: - Pinned: as before the fix

    @Test func aDigitStillPicksWhenNotAnswering() {
        let c = conversation()
        _ = c.handleKeyDown(k("1"))
        #expect(c.phase == .idle && !c.isQuestionChat && c.draft.isEmpty && c.refineText.isEmpty, "a digit picks the answer (inserted), as before")
    }

    @Test func theTriggerCharacterOnTheEmptyLineIsAsBefore() {
        let c = conversation()
        let before = c.draft
        _ = c.handleKeyDown(at)
        #expect(c.phase == .drafting && !c.isQuestionChat && c.draft == before + "@" && c.refineText.isEmpty, "as before: the trigger goes to the draft")
    }

    @Test func refiningAnAICommandsResultsWithAMarkIsAsBefore() {
        let c = refinement()
        let before = c.draft
        _ = c.handleKeyDown(k("-"))
        #expect(c.phase == .drafting && !c.isQuestionChat && c.draft == before + "-" && c.refineText.isEmpty, "as before: a refinement's mark goes to the draft")
    }
}
