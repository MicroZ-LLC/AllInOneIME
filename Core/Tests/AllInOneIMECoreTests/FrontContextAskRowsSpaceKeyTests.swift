import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// `@question`'s two rows with Space as the action key (the second review's S1'): its Space (two in a row in English,
/// one in Chinese with no pinyin composed) acts on the row the panel showed highlighted and keeps that highlight, as ⏎,
/// ⌥Space, an ⌥ tap and a recorded shortcut do (R10.3, R10.4, R10.6): the row with what's in front sends with the window
/// read, holds the key while it says "Reading…", and sends nothing while dimmed; the plain row sends the typed words.
/// Space types as before, and where there is no second row it acts as before.
extension FrontContextAskRowsTests {
    /// `composer` with Space as the action key.
    func spaceComposer(reads: Bool = true, mode: Language = .english) -> Composer {
        let c = composer(reads: reads, mode: mode)
        c.actionKey = .space
        return c
    }

    /// "@question summarize this page" (English; it points at the window once typing pauses), the pause over and its
    /// read asked for: the read's id.
    func pointedQuestion(_ c: Composer) throws -> Int {
        try pause(after: question("summarize this page", c), c)
    }

    /// The action key in English mode: the first Space types a space (nothing sent, the rows and highlight kept), the
    /// second acts.
    func spaceSpace(_ c: Composer) -> [Effect] {
        let rows = c.questionAskRows, highlighted = c.questionAskHighlighted
        let first = c.handleKeyDown(spaceKey).effects
        #expect(started(first) == nil && asks(first).isEmpty && c.draft.hasSuffix(" "), "the first Space: \(first)")
        #expect(c.questionAskRows == rows && c.questionAskHighlighted == highlighted,
                "the first Space moved the rows: \(c.questionAskRows) \(String(describing: c.questionAskHighlighted))")
        return c.handleKeyDown(spaceKey).effects
    }

    // MARK: - The row with what's in front

    /// English: the second row first and highlighted, its read in; Space Space sends the question with the window.
    @Test func spaceSpaceOnTheSecondRowSendsWithTheWindow() throws {
        let c = spaceComposer()
        _ = c.frontContextRead(slack, id: try pointedQuestion(c))
        #expect(c.questionAskRows == [withFront, ask] && c.questionAskHighlighted == 0, "\(c.questionAskRows)")
        let effects = spaceSpace(c)
        let (command, input) = try #require(started(effects), "\(effects)")
        #expect(command == .question && input == withContext("summarize this page", slack, c), "\(input)")
    }

    /// Chinese, nothing composed: one Space does it, on the second row with its read in.
    @Test func chineseSpaceOnTheSecondRowSendsWithTheWindow() throws {
        let c = spaceComposer(mode: .chinese)
        var effects = c.handleKeyDown(at).effects + type("question", c) + c.handleKeyDown(tab).effects
        effects += write(pinyin: "zongjiezhege", c)
        _ = c.frontContextRead(slack, id: try pause(after: effects, c))
        #expect(!c.engineState.isComposing && c.questionAskRows.first == withFront && c.questionAskHighlighted == 0)
        let sent = c.handleKeyDown(spaceKey).effects
        let (command, input) = try #require(started(sent), "\(sent)")
        #expect(command == .question && input == withContext("总结这个", slack, c), "\(input)")
    }

    /// The second row moved to with ↓ where the plain row leads (the text doesn't point): Space Space sends with the
    /// window, the highlight kept over the space the first Space typed.
    @Test func spaceSpaceOnTheSecondRowMovedToSendsWithTheWindow() throws {
        let c = spaceComposer()
        _ = c.frontContextRead(slack, id: try pause(after: question("summarize briefly", c), c))
        _ = c.handleKeyDown(downKey)
        #expect(c.questionAskRows == [ask, withFront] && c.questionAskHighlighted == 1, "\(c.questionAskRows)")
        let (_, input) = try #require(started(spaceSpace(c)))
        #expect(input == withContext("summarize briefly", slack, c), "\(input)")
    }

    // MARK: - "Reading…" and nothing readable

    /// "Reading…" (the read under way): the key is held, nothing sent; the read answers and the question goes with it.
    @Test(arguments: [Language.english, .chinese])
    func spaceWhileReadingHoldsTheKeyForTheRead(mode: Language) throws {
        let c = spaceComposer(mode: mode)
        let id: Int
        if mode == .english {
            id = try pointedQuestion(c)
        } else {
            let effects = c.handleKeyDown(at).effects + type("question", c) + c.handleKeyDown(tab).effects
            id = try pause(after: effects + write(pinyin: "zongjiezhege", c), c)
        }
        #expect(row(Self.secondRow, in: panel(c))?.comment == "Reading…" && c.questionAskHighlighted == 0)
        let held = mode == .english ? spaceSpace(c) : c.handleKeyDown(spaceKey).effects
        #expect(started(held) == nil && asks(held).isEmpty, "sent or read again while reading: \(held)")
        #expect(c.questionAskRows.first == withFront && c.questionAskHighlighted == 0)
        let (command, input) = try #require(started(c.frontContextRead(slack, id: id)), "not sent at the read")
        let typed = mode == .english ? "summarize this page" : "总结这个"
        #expect(command == .question && input == withContext(typed, slack, c), "\(input)")
    }

    /// "Reading…" with no read asked yet (no pause over): the key asks for it and is held; it sends at the answer.
    @Test func chineseSpaceBeforeThePauseAsksForTheReadAndHolds() throws {
        let c = spaceComposer(mode: .chinese)
        _ = c.handleKeyDown(at).effects + type("question", c) + c.handleKeyDown(tab).effects
        write(pinyin: "zongjiezhege", c)
        #expect(c.questionAskRows.first == withFront && c.questionAskHighlighted == 0, "\(c.questionAskRows)")
        let pressed = c.handleKeyDown(spaceKey).effects
        let id = try #require(asks(pressed).first, "no read for the key: \(pressed)")
        #expect(started(pressed) == nil)
        let (_, input) = try #require(started(c.frontContextRead(slack, id: id)))
        #expect(input == withContext("总结这个", slack, c), "\(input)")
    }

    /// Nothing readable: the second row dimmed and highlighted; Space sends nothing, the draft and the highlight stay,
    /// the line says how; ↓ to the plain row, then Space sends the typed words.
    @Test(arguments: [Language.english, .chinese])
    func spaceOnTheDimmedRowSendsNothing(mode: Language) throws {
        let c = spaceComposer(mode: mode)
        let id: Int, typed: String
        if mode == .english {
            (id, typed) = (try pointedQuestion(c), "summarize this page")
        } else {
            let effects = c.handleKeyDown(at).effects + type("question", c) + c.handleKeyDown(tab).effects
            (id, typed) = (try pause(after: effects + write(pinyin: "zongjiezhege", c), c), "总结这个")
        }
        _ = c.frontContextRead(nil, id: id)
        #expect(row(Self.dimmedText, in: panel(c))?.comment == Self.cantRead && c.questionAskHighlighted == 0)
        let pressed = mode == .english ? spaceSpace(c) : c.handleKeyDown(spaceKey).effects
        #expect(started(pressed) == nil && asks(pressed).isEmpty, "the dimmed row sent: \(pressed)")
        #expect(c.draft.hasPrefix("@question \(typed)") && c.questionAskRows.first == withFront && c.questionAskHighlighted == 0)
        #expect(status(panel(c)).contains(Self.cantRead) && c.attachment == nil, "\(status(panel(c)))")
        _ = c.handleKeyDown(downKey)
        let plain = c.handleKeyDown(spaceKey).effects  // English: a space already ends the text, so one Space acts
        let (command, input) = try #require(started(plain), "the plain row: \(plain)")
        #expect(command == .question && input == typed && c.attachment == nil, "\(input)")
    }

    // MARK: - The plain row

    /// The plain row moved to with ↓ under the second row (the text points, its read in): Space Space sends the typed
    /// words only, the highlight kept over the space the first Space typed.
    @Test func spaceSpaceOnThePlainRowSendsTheTypedWords() throws {
        let c = spaceComposer()
        _ = c.frontContextRead(slack, id: try pointedQuestion(c))
        _ = c.handleKeyDown(downKey)
        #expect(c.questionAskRows == [withFront, ask] && c.questionAskHighlighted == 1)
        let effects = spaceSpace(c)
        let (command, input) = try #require(started(effects), "\(effects)")
        #expect(command == .question && input == "summarize this page" && asks(effects).isEmpty && c.attachment == nil, "\(input)")
    }

    /// Chinese, the plain row first (no pointer) and the read in: Space sends the typed words.
    @Test func chineseSpaceOnThePlainRowSendsTheTypedWords() throws {
        let c = spaceComposer(mode: .chinese)
        var effects = c.handleKeyDown(at).effects + type("question", c) + c.handleKeyDown(tab).effects
        effects += write(pinyin: "zongjiexia", c)
        _ = c.frontContextRead(slack, id: try pause(after: effects, c))
        #expect(c.questionAskRows == [ask, withFront] && c.questionAskHighlighted == 0, "\(c.questionAskRows)")
        let (_, input) = try #require(started(c.handleKeyDown(spaceKey).effects))
        #expect(input == "总结下" && c.attachment == nil, "\(input)")
    }

    // MARK: - As last shown (R10.6)

    /// The panel showed no second row (the field not told yet); the session's answer comes, its panel not shown yet:
    /// Space acts on the rows shown, the typed words only, nothing read.
    @Test func spaceActsOnTheRowsAsLastShown() throws {
        var reads = false
        let c = spaceComposer(mode: .chinese)
        c.readsFrontContext = { reads }
        _ = c.handleKeyDown(at).effects + type("question", c) + c.handleKeyDown(tab).effects
        write(pinyin: "zongjiezhege", c)
        #expect(!c.offersAhead)
        c.panelShown(true)
        reads = true
        _ = c.aheadGateChanged()
        #expect(c.questionAskRows.first == withFront, "\(c.questionAskRows)")
        let effects = c.handleKeyDown(spaceKey).effects
        #expect(asks(effects).isEmpty && c.attachment == nil, "read for a key on a panel without the row: \(effects)")
        let (_, input) = try #require(started(effects), "\(effects)")
        #expect(input == "总结这个", "\(input)")
    }

    // MARK: - As before

    /// No second row (the field may not be read): Space types a space, Space Space sends the typed words; in Chinese,
    /// one Space does.
    @Test func withNoSecondRowSpaceIsAsBefore() throws {
        let c = spaceComposer(reads: false)
        _ = question("summarize this page", c)
        #expect(c.questionAskRows.isEmpty && c.draft == "@question summarize this page")
        let (command, input) = try #require(started(spaceSpace(c)))
        #expect(command == .question && input == "summarize this page" && c.attachment == nil)

        let chinese = spaceComposer(reads: false, mode: .chinese)
        _ = chinese.handleKeyDown(at).effects + type("question", chinese) + chinese.handleKeyDown(tab).effects
        write(pinyin: "zongjiezhege", chinese)
        #expect(chinese.questionAskRows.isEmpty)
        let (_, typed) = try #require(started(chinese.handleKeyDown(spaceKey).effects))
        #expect(typed == "总结这个")
    }

    /// Space between words types a space with the two rows up: the text goes on, nothing sent or held.
    @Test func spaceBetweenWordsStillTypesASpace() {
        let c = spaceComposer()
        _ = question("summarize this", c)
        let effects = type(" page", c)
        #expect(started(effects) == nil && c.draft == "@question summarize this page", "\(c.draft)")
    }
}
