import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// Ask AI's two rows (spec revision 10) with release-0.7.8's `@question` conversation (#290, "pickable drafts"): One @'s
/// free text has Ask AI first, the row with what's in front right after it, then Translate and Improve; a text that
/// points has that row first and highlighted, Ask AI second; the instant rules and a selection keep their rows.
/// `@question`'s draft, the one that starts a conversation, offers the two rows; a conversation with an answer in never
/// does, and its rows and keys are #290's. The window leaves only with the second row, shown and acted on (R10.6).
extension FrontContextAskRowsTests {
    /// The request `effects` started, with its id.
    func startedWithID(_ effects: [Effect]) -> (input: String, id: Int)? {
        for case let .startCommand(_, input, id) in effects { return (input, id) }
        return nil
    }

    /// The follow-up `effects` asked (`Effect.startRefine`).
    func refinement(_ effects: [Effect]) -> Refinement? {
        for case let .startRefine(refinement, _) in effects { return refinement }
        return nil
    }

    /// The model's answer for an email: a sentence, then a block of two versions (`QuestionChat.Drafts`).
    static let draftsAnswer = "Two versions.\n\n```drafts\nHi Ann, can we meet on [day]?\n---\nAnn, would [day] work?\n```"

    /// `c`'s answer `text` in, for the request `id`.
    func answer(_ text: String, id: Int, _ c: Composer) {
        _ = c.receive(ConversionResult(versions: [CandidateLine(text)]), isFinal: true, id: id)
    }

    // MARK: - One @ with free text

    /// Free text that doesn't point (a sentence, a question, another language): Ask AI first and highlighted (#290), Ask
    /// AI with what's in front right after it, then Translate and Improve, before the read and after it; ⏎ asks the typed
    /// words alone, though the second row was on screen.
    @Test func merged_freeTextHasAskAIFirstThenTheSecondRowThenTranslateAndImprove() throws {
        for text in ["thank you for the gift", "how do I sort a list", "東京駅で待ってます"] {
            let c = composer()
            _ = c.handleKeyDown(at)
            let effects = type(text, c)
            #expect(c.oneAtRows == [ask, withFront, translate, improve] && c.oneAtHighlighted == 0, "\(text): \(c.oneAtRows)")
            _ = c.frontContextRead(slack, id: try pause(after: effects, c))
            #expect(c.oneAtRows == [ask, withFront, translate, improve] && c.oneAtHighlighted == 0, "\(text): \(c.oneAtRows)")
            let model = panel(c)
            #expect(model.rows.prefix(2).map(\.text) == ["Ask AI", "Ask AI · with what's in front"] && model.highlighted == 0,
                    "\(text): \(model.rows.map(\.text))")
            let (command, input) = try #require(started(c.handleKeyDown(enterKey).effects), "\(text)")
            #expect(command == .question && input == text, "\(text): \(input)")
        }
    }

    /// A text that points ("总结这个"; "what does this page say"): the second row first and highlighted, Ask AI second,
    /// then Translate and Improve. ⏎ asks with the window; ↓ then ⏎ asks the typed words alone.
    @Test func merged_aPointingTextHasTheSecondRowFirstAskAISecond() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        let effects = write(pinyin: "zongjiezhege", c)
        #expect(c.oneAtRows == [withFront, ask, translate, improve] && c.oneAtHighlighted == 0, "\(c.oneAtRows)")
        _ = c.frontContextRead(slack, id: try pause(after: effects, c))
        let model = panel(c)
        #expect(model.rows.prefix(2).map(\.text) == ["Ask AI · with what's in front", "Ask AI"] && model.highlighted == 0)
        let (command, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(command == .question && input == withContext("总结这个", slack, c))

        let english = composer()
        _ = english.handleKeyDown(at)
        let typed = type("what does this page say", english)
        _ = english.frontContextRead(slack, id: try pause(after: typed, english))
        #expect(english.oneAtRows == [withFront, ask, translate, improve] && english.oneAtHighlighted == 0,
                "\(english.oneAtRows)")
        _ = english.handleKeyDown(downKey)
        let (_, plain) = try #require(started(english.handleKeyDown(enterKey).effects))
        #expect(plain == "what does this page say")
    }

    /// The instant rules keep their first row (a sum's value, a reminder's time): Ask AI where #290 has it after them,
    /// the second row right after Ask AI. Letters that name a command or one Latin token offer no second row: the rows
    /// as where nothing is read.
    @Test func merged_theInstantRulesKeepTheirRows() throws {
        let sum = composer()
        _ = sum.handleKeyDown(at)
        type("3 * 7 + 2", sum)
        #expect(sum.oneAtRows.first == .value("23") && Array(sum.oneAtRows.suffix(2)) == [ask, withFront], "\(sum.oneAtRows)")

        var due = DateComponents(year: 2026, month: 12, day: 11)
        (due.hour, due.minute) = (15, 0)
        let draft = ReminderDraft(title: "meeting", due: due, hasTime: true, date: Calendar.current.date(from: due))
        let reminder = composer()
        reminder.parseReminder = { $0.hasPrefix("meeting") ? draft : nil }
        _ = reminder.handleKeyDown(at)
        type("meeting tomorrow 3pm", reminder)
        let rows = reminder.oneAtRows
        #expect(rows.first == .reminder(draft), "\(rows)")
        let plain = try #require(rows.firstIndex(of: ask), "\(rows)")
        #expect(rows.indices.contains(plain + 1) && rows[plain + 1] == withFront && rows.filter { $0 == withFront }.count == 1,
                "\(rows)")

        for letters in ["tr", "3*7+2"] {
            let on = composer(), off = composer(reads: false)
            for c in [on, off] {
                _ = c.handleKeyDown(at)
                type(letters, c)
            }
            #expect(on.oneAtRows == off.oneAtRows && !on.oneAtRows.contains(withFront), "\(letters): \(on.oneAtRows)")
        }
    }

    /// A selection keeps its rows (#290): nothing typed, Translate or Improve by the selected text; an instruction typed,
    /// Edit first. No second row, nothing read: the selection is the context (R10.5).
    @Test func merged_aSelectionKeepsItsRows() {
        for typed in ["", "more formal"] {
            let on = composer(), off = composer(reads: false)
            var read: [Effect] = []
            for c in [on, off] {
                c.readSelection = { .init(text: "The report looks good") }
                _ = c.handleKeyDown(at)
                let effects = type(typed, c)
                if c === on { read = effects }
            }
            #expect(on.oneAtRows == off.oneAtRows && !on.oneAtRows.contains(withFront), "\(typed): \(on.oneAtRows)")
            #expect(pauses(read).isEmpty && asks(read).isEmpty, "\(typed): \(read)")
            let first = on.oneAtRows.first
            #expect(typed.isEmpty ? (first == translate || first == improve) : first == .edit, "\(typed): \(on.oneAtRows)")
        }
    }

    // MARK: - @question

    /// `@question`'s draft, the one that starts a conversation: Ask AI's two rows, plain first where the text doesn't
    /// point, the second first where it does; each sends as its row says.
    @Test func merged_questionsDraftOffersTheTwoRows() throws {
        let c = composer()
        let effects = question("move the meeting", c)
        #expect(c.questionAskRows == [ask, withFront] && c.questionAskHighlighted == 0, "\(c.questionAskRows)")
        _ = c.frontContextRead(slack, id: try pause(after: effects, c))
        let (command, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(command == .question && input == "move the meeting")

        let pointed = composer()
        let typed = question("summarize this", pointed)
        _ = pointed.frontContextRead(slack, id: try pause(after: typed, pointed))
        #expect(pointed.questionAskRows == [withFront, ask] && pointed.questionAskHighlighted == 0, "\(pointed.questionAskRows)")
        let (_, withWindow) = try #require(started(pointed.handleKeyDown(enterKey).effects))
        #expect(withWindow == withContext("summarize this", slack, pointed))
    }

    /// A conversation with an answer in (#290): no second row and no read while the next question is typed, even one that
    /// points; the panel and the keys exactly as where nothing is read (no row highlighted, the footer, ↓ onto version 1,
    /// ⇧⏎ inserting it); the next question asked as there, nothing of the window in it.
    @Test func merged_aConversationWithAnAnswerOffersNoSecondRow() throws {
        let on = composer(), off = composer(reads: false)
        for c in [on, off] {
            let effects = question("move the meeting", c)
            if c === on { _ = c.frontContextRead(slack, id: try pause(after: effects, c)) }
            let asked = try #require(startedWithID(c.handleKeyDown(enterKey).effects))
            #expect(asked.input == "move the meeting")
            answer(Self.draftsAnswer, id: asked.id, c)
            #expect(c.isQuestionChat && c.chatHighlight == nil)
        }
        func same(_ step: String) {
            let a = panel(on), b = panel(off)
            #expect(a.rows.map(\.text) == b.rows.map(\.text) && a.highlighted == b.highlighted && a.footer == b.footer
                    && a.chat?.inserts == b.chat?.inserts, "\(step): \(a.rows.map(\.text)) / \(b.rows.map(\.text))")
            #expect(!a.rows.contains { $0.text.contains("with what's in front") } && on.questionAskRows.isEmpty && !on.offersAhead,
                    "\(step)")
        }
        same("answered")
        #expect(panel(on).highlighted == nil, "the next question's line selected, no row")
        let typed = type("summarize this", on)
        type("summarize this", off)
        #expect(pauses(typed).isEmpty && asks(typed).isEmpty, "read in a conversation: \(typed)")
        same("the next question typed")
        let next = try #require(refinement(on.handleKeyDown(enterKey).effects))
        #expect(next == refinement(off.handleKeyDown(enterKey).effects), "\(next)")
        #expect(!String(describing: next).contains("Alice"), "the window went: \(next)")

        let keys = composer(), twin = composer(reads: false)
        for c in [keys, twin] {
            let effects = question("move the meeting", c)
            if c === keys { _ = c.frontContextRead(slack, id: try pause(after: effects, c)) }
            let asked = try #require(startedWithID(c.handleKeyDown(enterKey).effects))
            answer(Self.draftsAnswer, id: asked.id, c)
            _ = c.handleKeyDown(downKey)
        }
        #expect(keys.chatHighlight == 0 && panel(keys).highlighted == panel(twin).highlighted)
        let inserted = keys.handleKeyDown(shiftEnterKey).effects.compactMap { if case let .commit(text) = $0 { text } else { nil } }
        #expect(inserted == ["Hi Ann, can we meet on [day]?"], "\(inserted)")
    }

    /// R10.6 in a conversation: One @'s Ask AI (first for free text, #290) opens it with the typed words alone, and no round
    /// after reads or sends the window; one opened with the second row goes on without reading the window again: the next
    /// question goes on from the first round's request as it was sent, as after a screenshot's text.
    @Test func merged_theWindowGoesOnlyWithTheSecondRowActedOn() throws {
        let plain = composer()
        _ = plain.handleKeyDown(at)
        let effects = type("thank you for the gift", plain)
        _ = plain.frontContextRead(slack, id: try pause(after: effects, plain))
        let first = try #require(startedWithID(plain.handleKeyDown(enterKey).effects))
        #expect(first.input == "thank you for the gift")
        answer(Self.draftsAnswer, id: first.id, plain)
        try #require(plain.isQuestionChat)
        let typed = type("what about this", plain)
        #expect(pauses(typed).isEmpty && asks(typed).isEmpty)
        let next = try #require(refinement(plain.handleKeyDown(enterKey).effects))
        #expect(!String(describing: next).contains("Alice"), "the window went: \(next)")

        let picked = composer()
        _ = picked.handleKeyDown(at)
        let more = type("thank you for the gift", picked)
        _ = picked.frontContextRead(slack, id: try pause(after: more, picked))
        try highlight(withFront, picked)
        let sent = try #require(startedWithID(picked.handleKeyDown(enterKey).effects))
        #expect(sent.input == withContext("thank you for the gift", slack, picked))
        answer(Self.draftsAnswer, id: sent.id, picked)
        try #require(picked.isQuestionChat && picked.chatHighlight == nil)
        let again = type("shorter", picked)
        #expect(pauses(again).isEmpty && asks(again).isEmpty && !picked.offersAhead)
        let followUp = try #require(refinement(picked.handleKeyDown(enterKey).effects))
        #expect(followUp.request == .command(.question, input: sent.input), "\(followUp.request)")
    }
}
