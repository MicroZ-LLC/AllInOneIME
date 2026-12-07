import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// Ask AI's two rows (0.7.7, revision 8): wherever a typed request offers Ask AI (one @ with text, `@question`), the window
/// in front is read on the device once typing pauses, and the list offers "Ask AI" (what was typed) and "Ask AI · with
/// what's in front" (its comment the chip's text), next to each other; the pointer words only choose which is first. A row
/// picked sends at once; one whose read isn't in waits for it, and never sends a read made for another text.
struct FrontContextAskRowsTests {
    typealias Effect = Composer.Effect
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")
    let optionTwo = KeyEvent(keyCode: 0x13, characters: "™", charactersIgnoringModifiers: "2", modifiers: .option)
    let controlV = KeyEvent(keyCode: 0x09, characters: "\u{16}", charactersIgnoringModifiers: "v", modifiers: .control)
    let slack = FrontContext(app: "Slack", source: .conversation(name: "general", messages: ["Alice: lunch at 12?", "Bob: ok"]))
    let later = FrontContext(app: "Slack", source: .conversation(name: "general", messages: ["Alice: lunch at 12?", "Bob: ok",
                                                                                             "Carol: me too"]))
    let ask = OneAt.Action.write(.question)
    let withFront = OneAt.Action.askFront

    // MARK: - Helpers

    func composer(reads: Bool = true, mode: Language = .english) -> Composer {
        let engine = FakeEngine()
        engine.dictionary["zongjiexia"] = ["总结下"]
        engine.dictionary["zongjiezhege"] = ["总结这个"]
        engine.dictionary["zongjiexiazhege"] = ["总结下这个"]
        engine.dictionary["deyaodian"] = ["的要点"]
        engine.dictionary["zhejiadiandecaihenhaochi"] = ["这家店的菜很好吃"]
        let c = Composer(engine: engine, actionKey: .enter)
        c.setInputMode(mode)
        c.commands = Command.catalog([])
        c.readsFrontContext = { reads }
        return c
    }

    @discardableResult
    func type(_ text: String, _ c: Composer) -> [Effect] {
        text.flatMap { c.handleKeyDown($0 == " " ? spaceKey : k(String($0))).effects }
    }

    /// Pinyin `letters` typed, its first candidate picked with Space.
    @discardableResult
    func write(pinyin letters: String, _ c: Composer) -> [Effect] {
        type(letters, c) + c.handleKeyDown(spaceKey).effects
    }

    func asks(_ effects: [Effect]) -> [Int] {
        effects.compactMap { if case let .readFrontContext(id) = $0 { id } else { nil } }
    }

    func pauses(_ effects: [Effect]) -> [Int] {
        effects.compactMap { if case let .frontPause(id) = $0 { id } else { nil } }
    }

    func started(_ effects: [Effect]) -> (Command, String)? {
        for effect in effects {
            switch effect {
            case let .startCommand(command, input, _): return (command, input)
            case let .startConversion(input, _): return (.translate, input)
            default: continue
            }
        }
        return nil
    }

    /// Typing paused on what `effects` left: the read it asks for (its id).
    func pause(after effects: [Effect], _ c: Composer) throws -> Int {
        let id = try #require(pauses(effects).last, "no pause waited for: \(effects)")
        return try #require(asks(c.frontPaused(id: id)).first, "no read after the pause")
    }

    func withContext(_ typed: String, _ front: FrontContext, _ c: Composer) -> String {
        Prompt.withFrontContext(typed, front, limit: FrontContext.limit(c.provider))
    }

    func panel(_ c: Composer, _ language: String = "en") -> PanelModel {
        PanelPresenter(config: .default, language: language).model(for: c)
    }

    func row(_ text: String, in model: PanelModel) -> PanelModel.Row? { model.rows.first { $0.text == text } }

    // MARK: - The two rows and their order

    /// "@ 总结下" (no pointer): "Ask AI" first and highlighted, "Ask AI · with what's in front" second; once read, its
    /// comment names what would go, as the chip did; the plain row's says only what was typed goes.
    @Test func noPointerThePlainRowIsFirst() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        let effects = write(pinyin: "zongjiexia", c)
        #expect(c.draft == "@总结下" && Array(c.oneAtRows.prefix(2)) == [ask, withFront], "\(c.oneAtRows)")
        #expect(c.oneAtHighlighted == 0)
        #expect(row("Ask AI · with what's in front", in: panel(c))?.comment == "Reading…")
        let id = try pause(after: effects, c)
        _ = c.frontContextRead(slack, id: id)
        #expect(Array(c.oneAtRows.prefix(2)) == [ask, withFront] && c.oneAtHighlighted == 0)
        let model = panel(c)
        #expect(row("Ask AI · with what's in front", in: model)?.comment == "Slack: conversation, 2 messages", "\(model.rows)")
        #expect(row("Ask AI", in: model)?.comment == "Only what you typed · @question", "\(model.rows)")
        let zh = panel(c, "zh-Hans")
        #expect(row("问 AI · 带上眼前的内容", in: zh)?.comment == "Slack：对话，2 条消息", "\(zh.rows)")
        #expect(zh.highlighted == 0 && zh.rows.first?.text == "问 AI")
        // Nothing of the window is in the header: the row's comment says it.
        #expect(model.header.isEmpty && c.attachment == nil)
    }

    /// "@ 总结这个" (points): the row with what's in front is first and highlighted, from the first key on.
    @Test func aPointerPutsTheRowWithWhatIsInFrontFirst() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        let effects = write(pinyin: "zongjiezhege", c)
        #expect(Array(c.oneAtRows.prefix(2)) == [withFront, ask] && c.oneAtHighlighted == 0, "\(c.oneAtRows)")
        _ = c.frontContextRead(slack, id: try pause(after: effects, c))
        #expect(Array(c.oneAtRows.prefix(2)) == [withFront, ask] && c.oneAtHighlighted == 0)
        #expect(panel(c).rows.first?.text == "Ask AI · with what's in front")
    }

    /// The owner's "@ 总结下这个" (the bare 下 as 一下): it points at once; one key asks the AI with the window, not with the
    /// five characters alone.
    @Test func theOwnersRequestTakesTheWindowWithOneKey() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        let effects = write(pinyin: "zongjiexiazhege", c)
        #expect(c.draft == "@总结下这个" && c.oneAtRows.first == withFront && c.oneAtHighlighted == 0)
        _ = c.frontContextRead(slack, id: try pause(after: effects, c))
        let (command, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(command == .question && input == withContext("总结下这个", slack, c))
    }

    /// A spaced pointer that ends the text ("summarize this") counts once typing pauses on it, or at the action key.
    @Test func aSpacedPointerCountsAfterThePause() throws {
        let c = composer()
        _ = c.handleKeyDown(at)
        let effects = type("summarize this", c)
        #expect(Array(c.oneAtRows.prefix(2)) == [ask, withFront], "still being typed: \(c.oneAtRows)")
        _ = try pause(after: effects, c)
        #expect(Array(c.oneAtRows.prefix(2)) == [withFront, ask], "after the pause: \(c.oneAtRows)")
    }

    /// The pair is first of what a request offers (above Improve and Translate: the owner's mock-up), but a text that
    /// names a thing keeps its row first: a sum, a command's letters.
    @Test func thePairIsFirstOfWhatTheRequestOffers() {
        let statement = composer(mode: .chinese)
        _ = statement.handleKeyDown(at)
        write(pinyin: "zhejiadiandecaihenhaochi", statement)
        #expect(Array(statement.oneAtRows.prefix(2)) == [ask, withFront], "\(statement.oneAtRows)")
        #expect(statement.oneAtRows.contains(.write(.improve)))
        let sum = composer()
        _ = sum.handleKeyDown(at)
        type("3*7", sum)
        #expect(sum.oneAtRows.first == .value("21"), "\(sum.oneAtRows)")
        #expect(sum.oneAtRows.firstIndex(of: withFront) == sum.oneAtRows.firstIndex(of: ask).map { $0 + 1 })
        let name = composer()
        _ = name.handleKeyDown(at)
        type("transl", name)
        #expect(name.oneAtRows.first == .command(.translate), "\(name.oneAtRows)")
    }

    // MARK: - One key sends

    /// The action key on the row with what's in front, read: the request goes at once with the window's text; nothing
    /// more to press, no notice that a second key sends.
    @Test func oneKeySendsWithTheWindow() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        let effects = write(pinyin: "zongjiezhege", c)
        _ = c.frontContextRead(slack, id: try pause(after: effects, c))
        let sent = c.handleKeyDown(enterKey).effects
        let (command, input) = try #require(started(sent), "\(sent)")
        #expect(command == .question && input == withContext("总结这个", slack, c))
        #expect(sent.contains(.commandUsed("question")), "a with-context ask counts as Ask AI")
        #expect(!sent.contains(.notice(FrontContext.sendAgain(InterfaceWords(language: c.messages.language)))))
    }

    /// The plain row sends only what was typed: nothing of the window, read or not.
    @Test func thePlainRowSendsOnlyWhatWasTyped() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        let effects = write(pinyin: "zongjiezhege", c)
        _ = c.frontContextRead(slack, id: try pause(after: effects, c))
        _ = c.handleKeyDown(downKey)
        #expect(c.oneAtRows[c.oneAtHighlighted] == ask)
        let sent = c.handleKeyDown(enterKey).effects
        let (command, input) = try #require(started(sent))
        #expect(command == .question && input == "总结这个" && !input.contains("Alice"))
        #expect(sent.contains(.commandUsed("question")))
    }

    /// Its digit (⌥2) and a click pick it as the action key does.
    @Test func theRowsDigitAndAClickPickIt() throws {
        for click in [false, true] {
            let c = composer(mode: .chinese)
            _ = c.handleKeyDown(at)
            let effects = write(pinyin: "zongjiexia", c)
            _ = c.frontContextRead(slack, id: try pause(after: effects, c))
            let sent = click ? c.choose(index: 1) : c.handleKeyDown(optionTwo).effects
            let (command, input) = try #require(started(sent), "click: \(click): \(sent)")
            #expect(command == .question && input == withContext("总结下", slack, c))
        }
    }

    /// Tab does the row too, as it does any writing action's.
    @Test func tabDoesTheRow() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        let effects = write(pinyin: "zongjiezhege", c)
        _ = c.frontContextRead(slack, id: try pause(after: effects, c))
        let (_, input) = try #require(started(c.handleKeyDown(tab).effects))
        #expect(input == withContext("总结这个", slack, c))
    }

    // MARK: - While it is read

    /// Picked while "Reading…" shows (no pause yet): the read starts at once, nothing is sent; once read, the request
    /// goes with it, no further key.
    @Test func pickedWhileReadingItWaitsThenSends() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        write(pinyin: "zongjiezhege", c)
        let pressed = c.handleKeyDown(enterKey).effects
        let id = try #require(asks(pressed).first, "the read starts at the key: \(pressed)")
        #expect(started(pressed) == nil && c.oneAt != nil && c.draft == "@总结这个")
        #expect(row("Ask AI · with what's in front", in: panel(c))?.comment == "Reading…")
        let read = c.frontContextRead(slack, id: id)
        let (command, input) = try #require(started(read), "\(read)")
        #expect(command == .question && input == withContext("总结这个", slack, c))
    }

    /// The same once the pause asked for it: the key doesn't ask again, it waits for that read.
    @Test func pickedWhileThePausesReadRunsItWaitsForIt() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        let id = try pause(after: write(pinyin: "zongjiezhege", c), c)
        let pressed = c.handleKeyDown(enterKey).effects
        #expect(asks(pressed).isEmpty && started(pressed) == nil)
        #expect(started(c.frontContextRead(slack, id: id)) != nil)
    }

    /// Text edited after the read: the read was for another text, and is never sent; the row reads again ("Reading…"),
    /// and a pick waits for that read.
    @Test func textEditedAfterTheReadNeverSendsTheStaleRead() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        _ = c.frontContextRead(slack, id: try pause(after: write(pinyin: "zongjiezhege", c), c))
        write(pinyin: "deyaodian", c)
        #expect(c.draft == "@总结这个的要点")
        #expect(row("Ask AI · with what's in front", in: panel(c))?.comment == "Reading…")
        let index = try #require(c.oneAtRows.firstIndex(of: withFront))
        for _ in 0..<index { _ = c.handleKeyDown(downKey) }
        let pressed = c.handleKeyDown(enterKey).effects
        #expect(started(pressed) == nil, "\(pressed)")
        let id = try #require(asks(pressed).first, "read again for the text as it is now")
        let (_, input) = try #require(started(c.frontContextRead(later, id: id)))
        #expect(input == withContext("总结这个的要点", later, c) && input.contains("Carol: me too"))
    }

    /// Picked while it is read, then the text edited: the read that comes was the key's draft's, not this one's: nothing
    /// is sent.
    @Test func pickedThenEditedSendsNothing() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        write(pinyin: "zongjiezhege", c)
        let id = try #require(asks(c.handleKeyDown(enterKey).effects).first)
        _ = c.handleKeyDown(backspaceKey)
        let read = c.frontContextRead(slack, id: id)
        #expect(started(read) == nil && c.oneAt != nil && c.draft == "@总结这", "\(read)")
    }

    /// ↓ moved after the pick: that pick is no longer the key's; the read that comes sends nothing.
    @Test func pickedThenMovedSendsNothing() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        write(pinyin: "zongjiezhege", c)
        let id = try #require(asks(c.handleKeyDown(enterKey).effects).first)
        _ = c.handleKeyDown(downKey)
        #expect(started(c.frontContextRead(slack, id: id)) == nil)
    }

    /// The read timed out: the row goes for the draft (it isn't read again), a pick waiting for it sends nothing and says
    /// so; the plain row is first, and the next key sends without the window.
    @Test func aTimeoutTakesTheRowAway() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        write(pinyin: "zongjiezhege", c)
        let id = try #require(asks(c.handleKeyDown(enterKey).effects).first)
        let failed = c.frontContextFailed("too long", id: id)
        #expect(started(failed) == nil && failed.contains(.notice("too long")))
        #expect(!c.oneAtRows.contains(withFront) && c.oneAtRows.first == ask)
        #expect(c.startsWhenFrontRead == false)
        let (_, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(input == "总结这个")
    }

    // MARK: - Nothing readable

    /// Nothing readable (WeChat): only the plain row; with a pointer the hint line says how (a screenshot, ⌃V), once.
    @Test func nothingReadableLeavesOneRow() throws {
        let plain = composer(mode: .chinese)
        let hint = Effect.notice(FrontContext.nothingReadable(InterfaceWords(language: plain.messages.language)))
        _ = plain.handleKeyDown(at)
        let quiet = plain.frontContextRead(nil, id: try pause(after: write(pinyin: "zongjiexia", plain), plain))
        #expect(!plain.oneAtRows.contains(withFront) && plain.oneAtRows.first == ask)
        #expect(!quiet.contains(hint), "no pointer: quiet")
        let pointed = composer(mode: .chinese)
        _ = pointed.handleKeyDown(at)
        let said = pointed.frontContextRead(nil, id: try pause(after: write(pinyin: "zongjiezhege", pointed), pointed))
        #expect(!pointed.oneAtRows.contains(withFront) && pointed.oneAtRows.first == ask)
        #expect(said.contains(hint), "\(said)")
        // Not read again in the draft, the row not back: no flicker, no cost.
        #expect(pauses(type("a", pointed)).isEmpty && !pointed.oneAtRows.contains(withFront))
        // An empty window (a title, no text) is nothing readable too.
        let titled = composer(mode: .chinese)
        _ = titled.handleKeyDown(at)
        let id = try pause(after: write(pinyin: "zongjiexia", titled), titled)
        _ = titled.frontContextRead(FrontContext(app: "WeChat", source: .window(title: "WeChat", lines: [])), id: id)
        #expect(!titled.oneAtRows.contains(withFront))
    }

    // MARK: - When it is never read

    /// A selection or an attachment is the context: no second row, nothing read.
    @Test func aSelectionOrAnAttachmentHasNoSecondRow() throws {
        let selected = composer()
        selected.readSelection = { .init(text: "hello there") }
        _ = selected.handleKeyDown(at)
        let effects = type("explain", selected)
        #expect(!selected.oneAtRows.contains(withFront) && pauses(effects).isEmpty && asks(effects).isEmpty)
        let pasted = composer()
        _ = pasted.handleKeyDown(at)
        type("what", pasted)
        guard case let .readClipboard(id)? = pasted.handleKeyDown(controlV).effects.last,
              case let .recognizeText(_, recognition)? = pasted.pasted(.image(Data([1, 2, 3])), id: id).last else {
            Issue.record("no screenshot read")
            return
        }
        _ = pasted.recognized(ScreenText(transcript: ChatTranscript(messages: [.init(speaker: .unknown, text: "Error 42")],
                                                                    labelled: false)), id: recognition)
        let more = type(" is it", pasted)
        #expect(!pasted.oneAtRows.contains(withFront) && pasted.oneAtRows.first == ask && asks(more).isEmpty)
    }

    /// The switch off (or a field that may not be read: the session's `frontMayBeRead`), secure input, No AI: nothing is
    /// read, no second row.
    @Test func theSwitchOffSecureInputOrNoAIReadNothing() {
        let off = composer(reads: false)
        let secure = composer()
        secure.secureInputActive = { true }
        let noAI = composer()
        noAI.aiAllowed = { false }
        for c in [off, secure, noAI] {
            _ = c.handleKeyDown(at)
            let typed = type("summarize this", c)
            #expect(!c.oneAtRows.contains(withFront))
            if c === off { #expect(c.oneAtRows.first == ask, "Ask AI is first with the switch off too: one order") }
            let effects = typed + c.handleKeyDown(enterKey).effects
            #expect(pauses(effects).isEmpty && asks(effects).isEmpty, "\(effects)")
        }
    }

    // MARK: - Once per pause

    /// Each key waits for a pause; only the pause typing ended on reads, once; a read in flight isn't asked again, and the
    /// text typed on is read once the next pause comes.
    @Test func readOncePerPauseNotPerKey() throws {
        let c = composer()
        _ = c.handleKeyDown(at)
        let effects = type("summarize briefly", c)
        #expect(asks(effects).isEmpty && pauses(effects).count > 1)
        let ids = pauses(effects)
        #expect(asks(c.frontPaused(id: ids[0])).isEmpty, "an earlier pause ends unheard")
        let id = try #require(asks(c.frontPaused(id: ids[ids.count - 1])).first)
        #expect(asks(c.frontPaused(id: ids[ids.count - 1])).isEmpty, "once")
        let typedOn = type(" please", c)
        let again = try #require(pauses(typedOn).last)
        #expect(asks(c.frontPaused(id: again)).isEmpty, "one read at a time")
        let answered = c.frontContextRead(slack, id: id)
        #expect(asks(answered).count == 1, "the text typed on, read once that read is in: \(answered)")
        #expect(asks(c.frontPaused(id: again)).isEmpty)
    }

    // MARK: - @question

    /// `@question` offers the same two rows; ↓ and the action key send with the window.
    @Test func atQuestionOffersTheTwoRows() throws {
        let c = composer()
        var effects = c.handleKeyDown(at).effects
        effects += type("question", c) + c.handleKeyDown(tab).effects
        effects += type("summarize briefly", c)
        #expect(c.draftCommand == .question)
        #expect(panel(c).rows.map(\.text) == ["Ask AI", "Ask AI · with what's in front"], "\(panel(c).rows)")
        #expect(panel(c).highlighted == 0)
        _ = c.frontContextRead(slack, id: try pause(after: effects, c))
        #expect(panel(c).rows.last?.comment == "Slack: conversation, 2 messages")
        _ = c.handleKeyDown(downKey)
        #expect(panel(c).highlighted == 1)
        let (command, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(command == .question && input == withContext("summarize briefly", slack, c))
    }

    /// `@question` with a pointer: the row with what's in front first; one key sends it.
    @Test func atQuestionWithAPointerSendsWithTheWindowAtOnce() throws {
        let c = composer(mode: .chinese)
        var effects = c.handleKeyDown(at).effects
        effects += type("question", c) + c.handleKeyDown(tab).effects
        effects += write(pinyin: "zongjiezhege", c)
        #expect(panel(c).rows.first?.text == "Ask AI · with what's in front" && panel(c).highlighted == 0)
        _ = c.frontContextRead(slack, id: try pause(after: effects, c))
        let (_, input) = try #require(started(c.handleKeyDown(enterKey).effects))
        #expect(input == withContext("总结这个", slack, c))
    }

    /// Nothing typed after `@question`: no rows of its own (the recent questions, if any, as before).
    @Test func atQuestionWithNothingTypedHasNoRows() {
        let c = composer()
        let effects = c.handleKeyDown(at).effects + type("question", c) + c.handleKeyDown(tab).effects
        #expect(panel(c).rows.isEmpty && pauses(effects).isEmpty)
    }

    // MARK: - Other commands as before

    /// `@translate`, `@improve` and `@reply` keep the pointer's rule and the chip (no second row there yet).
    @Test func translateImproveAndReplyAreAsBefore() {
        for command in ["translate", "improve", "reply"] {
            let c = composer()
            var effects = c.handleKeyDown(at).effects
            effects += type(command, c) + c.handleKeyDown(tab).effects
            effects += type("this?", c)
            #expect(asks(effects).count == 1 && c.attachment == .front(.reading), "@\(command)")
            #expect(SessionText.attachmentHeader(c, language: "en") == ["Reading…"])
            let plain = composer()
            var none = plain.handleKeyDown(at).effects
            none += type(command, plain) + plain.handleKeyDown(tab).effects
            none += type("hello world", plain)
            #expect(asks(none).isEmpty && pauses(none).isEmpty && plain.attachment == nil, "@\(command)")
        }
    }

    /// A One @ row other than Ask AI's never takes the window, nor waits for it: Translate on "这个" translates "这个".
    @Test func otherRowsNeverTakeTheWindow() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        let effects = write(pinyin: "zongjiezhege", c)
        _ = c.frontContextRead(slack, id: try pause(after: effects, c))
        let rows = c.oneAtRows
        let translate = try #require(rows.firstIndex(of: .write(.translate)), "\(rows)")
        for _ in 0..<translate { _ = c.handleKeyDown(downKey) }
        let sent = c.handleKeyDown(enterKey).effects
        let (command, input) = try #require(started(sent), "\(sent)")
        #expect(command == .translate && input == "总结这个" && asks(sent).isEmpty)
    }

    // MARK: - VoiceOver

    /// VoiceOver says the row with its comment: what would go.
    @MainActor
    @Test func voiceOverSaysTheRowWithItsComment() throws {
        let c = composer(mode: .chinese)
        _ = c.handleKeyDown(at)
        _ = c.frontContextRead(slack, id: try pause(after: write(pinyin: "zongjiezhege", c), c))
        let model = panel(c)
        let first = try #require(model.rows.first)
        #if canImport(AppKit)
        #expect(PanelAccessibility.label(first).contains("Ask AI · with what's in front Slack: conversation, 2 messages"))
        #endif
        #expect(first.comment == "Slack: conversation, 2 messages")
    }

    // MARK: - The session

    /// The session reads once typing pauses, never in a password field; a pick sends with what it read.
    @Test func theSessionReadsOnThePauseNeverInAPasswordField() throws {
        for password in [false, true] {
            let asked = Locked(initialState: 0)
            var services = SessionServices(loadSettings: { Config.default })
            let read = slack
            services.frontContext = { _ in
                asked.withLock { $0 += 1 }
                return { read }
            }
            services.frontPause = 0.05
            let host = FakeHost(services: services)
            host.passwordField = password
            host.focus()
            host.composer.setInputMode(.english)
            host.type("@summarize briefly")
            if password {
                _ = host.settle(timeout: 0.5) { false }
                let second = ["Ask AI · with what's in front", "问 AI · 带上眼前的内容"]
                #expect(asked.withLock { $0 } == 0 && !(host.panel?.rows.contains { second.contains($0.text) } ?? false))
                continue
            }
            let named = ["Slack: conversation, 2 messages", "Slack：对话，2 条消息"]
            #expect(host.settle { host.panel?.rows.contains { named.contains($0.comment) } == true })
            #expect(asked.withLock { $0 } == 1)
        }
    }
}
