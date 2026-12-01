import Foundation
import Testing
@testable import AllInOneIMECore

struct ComposerTests {
    let final = ConversionResult(
        versions: [CandidateLine("Hi there."), CandidateLine("Hello."), CandidateLine("Hey.")],
        rewrites: [
            Rewrite(style: "润色", line: CandidateLine("你好呀！")),
            Rewrite(style: "简洁", line: CandidateLine("嗨！")),
            Rewrite(style: "正式", line: CandidateLine("您好！")),
        ])

    func rewrites(_ pairs: [(String, String)], complete: Bool = true) -> [Rewrite] {
        pairs.map { Rewrite(style: $0.0, line: CandidateLine($0.1, isComplete: complete)) }
    }

    /// Most tests below use the original Space action key; the "Action key" section covers
    /// ⌥Space (the default) and the Option tap.
    func composer(voice: Bool = true, key: ActionKey = .space) -> (Composer, FakeEngine) {
        let engine = FakeEngine()
        return (Composer(engine: engine, voiceEnabled: voice, actionKey: key), engine)
    }

    /// Composer in English mode.
    func english(key: ActionKey = .space) -> (Composer, FakeEngine) {
        let (c, e) = composer(key: key)
        c.setInputMode(.english)
        return (c, e)
    }

    /// "@improve " picked from the palette ("@i", Tab), in English mode with `english`: what is typed
    /// next is the sentence to improve.
    func improveDraft(key: ActionKey = .space, english: Bool = false) -> (Composer, FakeEngine) {
        let (c, e) = composer(key: key)
        if english { c.setInputMode(.english) }
        _ = c.handleKeyDown(at)
        type("i", c)
        _ = c.handleKeyDown(tab)
        #expect(c.draft == "@improve ")
        return (c, e)
    }

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(k(String(ch))) }
    }

    /// Draft "@improve 你好" with a request in flight (id 1).
    func translating() -> (Composer, FakeEngine) {
        let (c, e) = improveDraft()
        type("nihao", c)
        _ = c.handleKeyDown(spaceKey)
        _ = c.handleKeyDown(spaceKey)
        return (c, e)
    }

    @Test func improveInsideTranslateIsOffered() {
        let (c, _) = composer(key: .optionTap)
        c.commands = Command.builtins
        _ = c.handleKeyDown(at)
        type("t", c)
        _ = c.handleKeyDown(tab)
        #expect(c.draft == "@translate ")
        _ = c.handleKeyDown(at)
        // Inside @translate: @improve is offered (with the commands that fetch something), and "i" stays a letter.
        #expect(c.paletteMatches.contains(.improve) && !c.paletteMatches.contains(.question))
        type("i", c)
        #expect(c.draft == "@translate @i" && c.paletteMatches == [.improve])
        _ = c.handleKeyDown(tab)
        #expect(c.draft == "@translate @improve ")
        // Once there, it isn't offered again.
        _ = c.handleKeyDown(at)
        #expect(!c.paletteMatches.contains(.improve) && !c.paletteMatches.contains(.translate))
    }

    @Test func aResultIsTypedOutWhenAsked() {
        let (c, _) = translating()
        c.typesResults = true
        _ = c.receive(ConversionResult(versions: [CandidateLine("Hello.")]), isFinal: true, id: 1)
        let effects = c.handleKeyDown(spaceKey).effects
        // The draft goes (nothing inserted at once), then the line is typed out.
        #expect(effects.contains(.typeOut("Hello.")) && !effects.contains(.commit("Hello.")))
        #expect(c.phase == .idle && c.draft.isEmpty)
    }

    @Test func translationsAreRowsWithTheirLanguage() {
        let (c, _) = translating()
        let result = ConversionResult(translations: [Translation(language: OutputLanguage("ja"), line: CandidateLine("すごいね")),
                                                     Translation(language: .english, line: CandidateLine("Awesome"))],
                                      rewrites: [Rewrite(style: "简洁", line: CandidateLine("好"))])
        _ = c.receive(result, isFinal: true, id: 1)
        #expect(c.choices.map(\.kind) == [.original, .translation("ja"), .translation("en"), .rewrite("简洁")])
        #expect(c.choices.map(\.label) == ["0", "1", "2", "3"])  // numbered on, as shown
        #expect(c.highlighted == 1)  // the first translation, not the original
    }

    @Test func idlePassesThroughNonLetters() {
        let (c, _) = composer()
        for key in [k("1"), spaceKey, enterKey, backspaceKey, escKey, upKey, k("c", mods: .command)] {
            #expect(c.handleKeyDown(key) == .passThrough)
        }
        #expect(c.phase == .idle)
    }

    @Test func typingShowsPinyinAndCandidates() {
        let (c, _) = composer()
        let r = c.handleKeyDown(k("n"))
        #expect(r.handled)
        #expect(r.effects == [.updateMarkedText, .showPanel])
        type("ihao", c)
        #expect(c.markedText == "nihao")
        #expect(c.markedCursor == 5)
        #expect(c.engineState.candidates.map(\.text) == ["你好", "拟好"])
        #expect(c.phase == .drafting)
    }

    @Test func firstSpaceDraftsSecondSpaceTranslates() {
        let (c, _) = improveDraft()
        type("nihao", c)
        let confirm = c.handleKeyDown(spaceKey)
        #expect(commits(confirm).isEmpty)
        #expect(c.draft == "@improve 你好")
        #expect(c.markedText == "improve › 你好")
        #expect(confirm.effects.contains(.showPanel))  // hint: Space translates
        let translate = c.handleKeyDown(spaceKey)
        #expect(translate.effects == [.startConversion(input: "你好", id: 1), .updateMarkedText, .showPanel,
                                                      .commandUsed("improve")])
        #expect(c.phase == .translating(id: 1))
        #expect(c.markedText == "improve › 你好")
    }

    @Test func sentenceBuiltFromSeveralPiecesAndPunctuation() {
        let (c, _) = improveDraft()
        type("wo", c)
        _ = c.handleKeyDown(spaceKey)
        type("jintian", c)
        #expect(c.markedText == "improve › 我jintian")
        #expect(c.markedCursor == 18)
        _ = c.handleKeyDown(k("2"))  // pick 金天 by digit
        #expect(c.draft == "@improve 我金天")
        _ = c.handleKeyDown(backspaceKey)
        #expect(c.draft == "@improve 我金")
        _ = c.handleKeyDown(k(","))
        #expect(c.draft == "@improve 我金，")
        _ = c.handleKeyDown(k("3"))  // engine ignores digits when idle: stays in the sentence
        #expect(c.draft == "@improve 我金，3")
        let r = c.handleKeyDown(spaceKey)
        #expect(r.effects.first == .startConversion(input: "我金，3", id: 1))
    }

    @Test func punctuationAndRawLettersWithNothingPendingAreInsertedDirectly() {
        let (c, _) = composer()
        #expect(commits(c.handleKeyDown(k(","))) == ["，"])
        type("hello", c)
        #expect(commits(c.handleKeyDown(enterKey)) == ["hello"])
        #expect(c.phase == .idle)
    }

    @Test func pickedDatesAndEmojiGoStraightIn() {
        let (c, e) = composer()
        e.dictionary["rq"] = ["2026-10-06"]
        e.dictionary["hi"] = ["👋"]
        type("rq", c)
        #expect(commits(c.handleKeyDown(spaceKey)) == ["2026-10-06"] && c.phase == .idle)
        type("hi", c)
        #expect(commits(c.choose(index: 0)) == ["👋"] && c.draft.isEmpty)  // mouse click
    }

    @Test func escapeDiscardsTheDraft() {
        let (c, _) = improveDraft()
        type("nihao", c)
        _ = c.handleKeyDown(spaceKey)
        #expect(c.handleKeyDown(escKey).effects == [.updateMarkedText, .hidePanel])
        #expect(c.phase == .idle)
        #expect(c.markedText.isEmpty)
    }

    @Test func levelTwoSpaceWaitsForFirstEnglishLine() {
        let (c, _) = translating()
        let partial = ConversionResult(versions: [CandidateLine("Hi th", isComplete: false)])
        #expect(c.receive(partial, isFinal: false, id: 1) == [.showPanel])
        #expect(c.highlighted == 1)
        #expect(c.handleKeyDown(spaceKey).effects.isEmpty)
        #expect(c.phase == .translating(id: 1))
        #expect(commits(c.handleKeyDown(k("0"))) == ["你好"])  // the original is always ready
    }

    @Test func levelTwoChoices() {
        let (c, _) = translating()
        _ = c.receive(final, isFinal: true, id: 1)
        #expect(c.phase == .choosing)
        #expect(c.choices.map(\.label) == ["0", "1", "2", "3", "4", "5", "6"])
        #expect(c.choices.map(\.kind) == [.original, .version, .version, .version,
                                          .rewrite("润色"), .rewrite("简洁"), .rewrite("正式")])
        #expect(commits(c.handleKeyDown(spaceKey)) == ["Hi there."])
        #expect(c.phase == .idle)

        for (digit, expected) in [("2", "Hello."), ("4", "你好呀！"), ("5", "嗨！"), ("6", "您好！"), ("0", "你好")] {
            let (d, _) = translating()
            _ = d.receive(final, isFinal: true, id: 1)
            #expect(commits(d.handleKeyDown(k(digit))) == [expected])
        }
        let (e, _) = translating()
        _ = e.receive(final, isFinal: true, id: 1)
        #expect(e.handleKeyDown(k("9")).effects.isEmpty)
        #expect(commits(e.handleKeyDown(enterKey)) == ["Hi there."])  // like Space: the highlighted row
    }

    @Test func returnInsertsTheHighlightedRow() {
        let (c, _) = translating()
        _ = c.receive(final, isFinal: true, id: 1)
        _ = c.handleKeyDown(downKey)
        #expect(commits(c.handleKeyDown(enterKey)) == ["Hello."])
        // Row 0 is the sentence as typed.
        let (d, _) = translating()
        _ = d.receive(final, isFinal: true, id: 1)
        _ = d.handleKeyDown(upKey)
        #expect(commits(d.handleKeyDown(enterKey)) == ["你好"])
        // Before the first line is complete Return waits, like Space; 0 is always ready.
        let (e, _) = translating()
        _ = e.receive(ConversionResult(versions: [CandidateLine("Hi th", isComplete: false)]), isFinal: false, id: 1)
        #expect(e.handleKeyDown(enterKey) == .consumed() && e.phase == .translating(id: 1))
        #expect(commits(e.handleKeyDown(k("0"))) == ["你好"])
    }

    @Test func arrowsMoveHighlightAndWrap() {
        let (c, _) = translating()
        _ = c.receive(final, isFinal: true, id: 1)
        _ = c.handleKeyDown(downKey)
        #expect(c.highlighted == 2)
        _ = c.handleKeyDown(upKey)
        _ = c.handleKeyDown(upKey)
        #expect(c.highlighted == 0)
        _ = c.handleKeyDown(upKey)
        #expect(c.highlighted == 6)
        #expect(commits(c.handleKeyDown(spaceKey)) == ["您好！"])
    }

    @Test func rewritesThatOnlyChangePunctuationAreHidden() {
        let (c, _) = translating()
        _ = c.receive(ConversionResult(versions: [CandidateLine("Hi.")], rewrites: rewrites([("润色", " 你好 ")])),
                      isFinal: true, id: 1)
        #expect(c.choices.map(\.label) == ["0", "1"])

        let (d, _) = translating()
        _ = d.receive(ConversionResult(versions: [CandidateLine("Hi.")],
                                       rewrites: rewrites([("润色", "你好。"), ("正式", "您好。")])),
                      isFinal: true, id: 1)
        // "你好。" is the original plus a full stop: hidden, and the formal rewrite takes the next label, 2.
        #expect(d.choices.map(\.label) == ["0", "1", "2"])
        #expect(d.choices.last?.kind == .rewrite("正式"))
        #expect(commits(d.handleKeyDown(k("2"))) == ["您好。"])

        let (e, _) = translating()
        _ = e.receive(ConversionResult(versions: [CandidateLine("Hi.")],
                                       rewrites: rewrites([("润色", "您好！"), ("正式", "您好。")])),
                      isFinal: true, id: 1)
        #expect(e.choices.map(\.label) == ["0", "1", "2"])  // 正式 (formal) repeats the 润色 (polish) wording
        #expect(e.choices.last?.kind == .rewrite("润色"))
    }

    @Test func rewritesFollowTheModelsOrder() {
        let (c, _) = translating()
        _ = c.receive(ConversionResult(versions: [CandidateLine("Hi.")],
                                       rewrites: rewrites([("委婉", "你好呀，打扰啦"), ("口语", "嗨～")])),
                      isFinal: true, id: 1)
        #expect(c.choices.map(\.kind) == [.original, .version, .rewrite("委婉"), .rewrite("口语")])
        #expect(c.choices.map(\.label) == ["0", "1", "2", "3"])
    }

    @Test func rewritesAppearOnceComplete() {
        let (c, _) = translating()
        _ = c.receive(ConversionResult(versions: [CandidateLine("Hi.")], rewrites: rewrites([("润色", "你好")], complete: false)),
                      isFinal: false, id: 1)
        #expect(c.choices.map(\.label) == ["0", "1"])  // could still turn out to be a copy
        _ = c.receive(ConversionResult(versions: [CandidateLine("Hi.")],
                                       rewrites: rewrites([("润色", "你好呀！")]) + rewrites([("简洁", "嗨")], complete: false)),
                      isFinal: false, id: 1)
        #expect(c.choices.map(\.label) == ["0", "1", "2"])
        _ = c.receive(final, isFinal: true, id: 1)
        #expect(c.choices.map(\.label) == ["0", "1", "2", "3", "4", "5", "6"])
        #expect(c.phase == .choosing)
    }

    @Test func onlyChineseRewritesStillMakeAResult() {
        let (c, _) = translating()
        _ = c.receive(ConversionResult(rewrites: rewrites([("正式", "您好！")])), isFinal: true, id: 1)
        #expect(c.phase == .choosing)
        #expect(c.choices[c.highlighted].kind == .rewrite("正式"))
    }

    @Test func escapeAndBackspaceReturnToTheDraft() {
        for key in [escKey, backspaceKey] {
            let (c, _) = translating()
            let r = c.handleKeyDown(key)
            #expect(r.effects == [.cancelConversion, .updateMarkedText, .showPanel])
            #expect(c.phase == .drafting)
            #expect(c.draft == "@improve 你好")
        }
    }

    @Test func typingInLevelTwoContinuesTheSentence() {
        let (c, _) = translating()
        let r = c.handleKeyDown(k("w"))
        #expect(r.effects.first == .cancelConversion)
        #expect(c.phase == .drafting)
        #expect(c.markedText == "improve › 你好w")
        type("o", c)
        _ = c.handleKeyDown(spaceKey)
        #expect(c.draft == "@improve 你好我")
        #expect(c.handleKeyDown(spaceKey).effects.first == .startConversion(input: "你好我", id: 2))
    }

    @Test func staleUpdatesAreIgnored() {
        let (c, _) = translating()
        _ = c.handleKeyDown(escKey)
        _ = c.handleKeyDown(spaceKey)  // id 2
        #expect(c.receive(final, isFinal: true, id: 1).isEmpty)
        #expect(c.fail("boom", id: 1).isEmpty)
        #expect(c.phase == .translating(id: 2))
    }

    @Test func failureRetriesWithSpace() {
        let (c, _) = translating()
        #expect(c.fail("超时", id: 1) == [.showPanel])
        #expect(c.phase == .failed("超时"))
        #expect(c.handleKeyDown(spaceKey).effects.first == .startConversion(input: "你好", id: 2))
        _ = c.receive(.empty, isFinal: true, id: 2)
        #expect(c.phase == .failed("没有得到结果"))
        #expect(commits(c.handleKeyDown(enterKey)) == ["你好"])
    }

    @Test func withoutACommandSpaceCommitsStraightFromTheEngine() {
        let (c, _) = composer()
        type("nihao", c)
        let r = c.handleKeyDown(spaceKey)
        #expect(commits(r) == ["你好"])
        #expect(c.phase == .idle)
        #expect(c.handleKeyDown(spaceKey) == .passThrough)
    }

    @Test func shiftAloneTogglesLatinAndKeepsTypedLetters() {
        let (c, e) = composer()
        type("ni", c)
        #expect(c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 10).isEmpty)
        let r = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 10.1)
        #expect(commits(r) == ["ni"])
        #expect(r.contains(.notice("英")))
        #expect(e.ascii)
        #expect(c.handleKeyDown(k("a")) == .passThrough)  // Latin letters go to the app

        // Shift used for a capital letter is not a toggle.
        _ = c.handleFlagsChanged(keyCode: VirtualKey.rightShift, modifiers: .shift, timestamp: 11)
        _ = c.handleKeyDown(k("A", mods: .shift))
        #expect(c.handleFlagsChanged(keyCode: VirtualKey.rightShift, modifiers: [], timestamp: 11.1).isEmpty)
        #expect(e.ascii)
        // Shift together with another modifier (e.g. ⌘⇧4) is not a toggle either.
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 12)
        _ = c.handleFlagsChanged(keyCode: 0x37, modifiers: [.shift, .command], timestamp: 12.05)
        #expect(c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .command, timestamp: 12.1).isEmpty)
        #expect(e.ascii)
        // Holding Shift (e.g. for a Shift-click selection) is not a toggle.
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 13)
        #expect(c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 14).isEmpty)
        #expect(e.ascii)

        // Nor is a quick Shift-click (the click never reaches the input method; the app is asked).
        var asked: TimeInterval?
        c.pointerUsedWithin = { asked = $0; return true }
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 14.5)
        #expect(c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 14.7).isEmpty)
        #expect(e.ascii && abs((asked ?? 0) - 0.2) < 0.001)  // since Shift went down
        c.pointerUsedWithin = { _ in false }

        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 15)
        #expect(c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 15.2).contains(.notice("中")))
        #expect(!e.ascii)
    }

    @Test func withOneInputLanguageShiftDoesntSwitch() {
        let (c, e) = composer()
        c.inputLanguages = [.chinese]
        type("ni", c)
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 10)
        #expect(c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 10.1).isEmpty)
        #expect(!e.ascii && c.engineState.isComposing)  // still pinyin, the letters still being typed
        // Both on again: Shift switches.
        c.inputLanguages = [.chinese, .english]
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 11)
        #expect(c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 11.1).contains(.notice("英")))
        #expect(e.ascii)
    }

    @Test func latinLettersAfterChineseStayInTheDraft() {
        let (c, e) = improveDraft()
        type("nihao", c)
        _ = c.handleKeyDown(spaceKey)
        e.ascii = true
        type("ok", c)
        #expect(c.draft == "@improve 你好ok")
    }

    @Test func latinModeSpaceSeparatesWordsAndDoubleSpaceTranslates() {
        let (c, e) = improveDraft()
        type("wo", c)
        _ = c.handleKeyDown(spaceKey)
        e.ascii = true
        c.refreshEngineState()
        type("check", c)
        #expect(c.handleKeyDown(spaceKey).effects == [.updateMarkedText, .showPanel])
        type("it", c)
        _ = c.handleKeyDown(spaceKey)
        #expect(c.draft == "@improve 我check it ")
        let r = c.handleKeyDown(spaceKey)
        #expect(r.effects.first == .startConversion(input: "我check it", id: 1))
    }

    @Test func commitAllAndCommitAsTyped() {
        let (c, _) = improveDraft()
        type("wo", c)
        _ = c.handleKeyDown(spaceKey)
        type("nihao", c)
        // A command not run yet goes, nothing typed in (the owner, 2026-11-15: CommandDraftKeysTests).
        #expect(commits(c.commitAll()).isEmpty && c.draft.isEmpty)
        #expect(c.phase == .idle)
        #expect(!c.engineState.isComposing)

        let (d, _) = improveDraft()
        type("wo", d)
        _ = d.handleKeyDown(spaceKey)
        type("ni", d)
        #expect(commits(d.commitAsTyped()) == ["@improve 我ni"])  // a request refused in a known password field
        #expect(d.markedText.isEmpty)

        // A command that ran stops, nothing typed in (the integrator, 2026-11-15).
        let (t, _) = translating()
        #expect(t.commitAll() == [.cancelConversion, .hidePanel, .updateMarkedText])
        let (p, _) = composer()  // pinyin alone: converted
        type("nihao", p)
        #expect(commits(p.commitAll()) == ["你好"])
        let (idle, _) = composer()
        #expect(idle.commitAll() == [.hidePanel, .updateMarkedText])
    }

    @Test func mouseSelectsCandidatesAtBothLevels() {
        let (c, _) = improveDraft()
        type("nihao", c)
        _ = c.choose(index: 1)
        #expect(c.draft == "@improve 拟好")
        _ = c.handleKeyDown(spaceKey)
        _ = c.receive(final, isFinal: true, id: 1)
        #expect(commits(c.choose(index: 3)) == ["Hey."])
    }

    @Test func notReadyEngineLetsKeysThroughWithOneNotice() {
        let c = Composer(engine: nil)
        #expect(c.handleKeyDown(k("n")) == Composer.Response(effects: [.notice("词库准备中，稍候可用")], handled: false))
        #expect(c.handleKeyDown(k("i")) == .passThrough)
    }

    @Test func capsLockTypesDirectlyWhenIdle() {
        let (c, _) = composer()
        #expect(c.handleKeyDown(k("W", mods: .capsLock)) == .passThrough)
    }

    // MARK: - English drafts

    @Test func englishInACommandAndDoubleSpaceSendsIt() {
        let (c, _) = english()
        // Without a command, Space and letters are the app's.
        #expect(c.handleKeyDown(spaceKey) == .passThrough && c.handleKeyDown(k("o")) == .passThrough)
        _ = c.handleKeyDown(at)
        type("i", c)
        _ = c.handleKeyDown(tab)
        let r = c.handleKeyDown(k("o"))
        #expect(r.handled && r.effects == [.updateMarkedText, .showPanel])
        type("k", c)
        #expect(c.draft == "@improve ok" && c.isLatinDraft && c.markedText == "improve › ok")
        #expect(!c.spaceActs)
        #expect(c.handleKeyDown(spaceKey).effects == [.updateMarkedText, .showPanel])
        type("go", c)
        _ = c.handleKeyDown(spaceKey)
        #expect(c.draft == "@improve ok go " && c.spaceActs)
        #expect(c.handleKeyDown(spaceKey).effects.first == .startConversion(input: "ok go", id: 1))
    }

    @Test func shortcutsDropAnEnglishCommandAndReachTheApp() {
        // A command not run yet isn't typed in (the owner, 2026-11-15: CommandDraftKeysTests): ⌘A drops it and is the
        // app's; ⌘⏎ runs it, as ⏎.
        let (c, _) = improveDraft(english: true)
        type("ok", c)
        let r = c.handleKeyDown(KeyEvent(keyCode: 0x00, characters: "a", modifiers: .command))
        #expect(!r.handled && commits(r).isEmpty)
        #expect(c.phase == .idle && c.draft.isEmpty)
        let (d, _) = improveDraft(english: true)
        type("ok", d)
        let run = d.handleKeyDown(KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command))
        #expect(run.handled && commits(run).isEmpty && d.isLevelTwo)
        // Editing keys stay with the command (Return runs it, Esc clears it); ← moves the cursor in its text.
        let editingKeys = [upKey, downKey, KeyEvent(keyCode: VirtualKey.tab, characters: "\t"),
                           KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}")]
        for key in editingKeys {
            let (c, _) = improveDraft(english: true)
            type("ok", c)
            #expect(c.handleKeyDown(key).handled && c.draft == "@improve ok", "\(key)")
        }
    }

    @Test func englishDraftEditing() {
        let (c, _) = improveDraft(english: true)
        type("caf", c)
        // ⌥E is a dead key (no characters); the next key then types é.
        let dead = c.handleKeyDown(KeyEvent(keyCode: 0x0E, characters: "", charactersIgnoringModifiers: "e", modifiers: .option))
        #expect(dead.handled && commits(dead).isEmpty && c.draft == "@improve caf")
        _ = c.handleKeyDown(k("é"))
        #expect(c.draft == "@improve café")
    }

    @Test func englishDraftEditingKeys() {
        let (c, _) = improveDraft(english: true)
        type("okk", c)
        _ = c.handleKeyDown(backspaceKey)
        #expect(c.draft == "@improve ok")
        _ = c.handleKeyDown(k("é"))  // no librime key for it: still part of the sentence
        _ = c.handleKeyDown(k("!", mods: .shift))
        #expect(c.draft == "@improve oké!")
        for _ in 0..<4 { _ = c.handleKeyDown(backspaceKey) }
        #expect(c.draft == "@improve " && c.phase == .drafting)
        // Deleting into the command's name brings the list back (one @); Esc then leaves it as typed.
        _ = c.handleKeyDown(backspaceKey)
        #expect(c.paletteQuery == "improve" && c.paletteMatches == [.improve])
        #expect(commits(c.handleKeyDown(escKey)) == ["@improve"] && c.phase == .idle)
        #expect(c.handleKeyDown(backspaceKey) == .passThrough)
    }

    @Test func pinyinAfterAnEnglishDraftMakesItAChineseSentence() {
        let (c, _) = improveDraft(english: true)
        type("ok", c)
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 1)
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 1.1)
        type("nihao", c)
        _ = c.handleKeyDown(spaceKey)
        #expect(c.draft == "@improve ok你好" && !c.isLatinDraft)
        #expect(c.handleKeyDown(enterKey).effects.first == .startConversion(input: "ok你好", id: 1))
    }

    @Test func defaultInputModeOnlyAppliesWhenIdle() {
        let (c, e) = composer()
        c.setInputMode(.english)
        #expect(e.ascii && c.engineState.isAsciiMode)
        c.setInputMode(.chinese)
        #expect(!e.ascii)
        type("ni", c)
        c.setInputMode(.english)
        #expect(!e.ascii)  // composing: left alone
    }

    @Test func rewritesRepeatingAMainVersionAreHidden() {
        let (c, _) = improveDraft(english: true)
        type("hi", c)
        _ = c.handleKeyDown(spaceKey)
        _ = c.handleKeyDown(spaceKey)
        _ = c.receive(ConversionResult(versions: [CandidateLine("Hi there!"), CandidateLine("Hello!")],
                                       rewrites: rewrites([("润色", "Hi there."), ("简洁", "Hey.")])),
                      isFinal: true, id: 1)
        #expect(c.choices.map(\.label) == ["0", "1", "2", "3"])
        #expect(c.choices.last?.text == "Hey.")
    }

    // MARK: - Voice

    /// The voice key, the right ⌘ (`ModifierRoles.mac`), down / up as modifier changes report it (device bit included).
    func voiceKeyDown(_ c: Composer) -> [Composer.Effect] {
        c.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [.command, .rightCommand], timestamp: 0)
    }

    func voiceKeyUp(_ c: Composer) -> [Composer.Effect] {
        c.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [], timestamp: 0)
    }

    /// Press and hold past the arming delay: dictation starts.
    func startDictation(_ c: Composer) -> [Composer.Effect] {
        #expect(voiceKeyDown(c) == [.armVoice(delay: Composer.voiceArmDelay)])
        return c.voiceHoldElapsed()
    }

    @Test func holdingRightCommandDictatesIntoTheDraft() {
        let (c, _) = improveDraft()
        #expect(voiceKeyDown(c) == [.armVoice(delay: Composer.voiceArmDelay)])
        #expect(c.voice == .off && c.draft == "@improve ")  // nothing happens until the hold is confirmed
        #expect(c.voiceHoldElapsed() == [.updateMarkedText, .showPanel, .startVoice(id: 1, language: .chinese)])
        #expect(c.voice == .listening(id: 1, text: "") && c.isComposing && c.wantsPanel)
        #expect(c.voiceText("我今天", id: 1) == [.updateMarkedText, .showPanel])
        #expect(c.markedText == "improve › 我今天" && c.markedCursor == 13)
        #expect(voiceKeyUp(c) == [.stopVoice(id: 1), .showPanel])
        #expect(c.voice == .finishing(id: 1, text: "我今天"))
        #expect(c.voiceFinished("我今天有点不舒服", id: 1) == [.updateMarkedText, .showPanel])
        #expect(c.voice == .off && c.draft == "@improve 我今天有点不舒服" && c.phase == .drafting)
        #expect(c.handleKeyDown(spaceKey).effects.first == .startConversion(input: "我今天有点不舒服", id: 1))
    }

    @Test(MacTerms()) func tapsAndCommandShortcutsNeverStartDictation() {
        // A tap: released before the hold is confirmed.
        let (c, _) = composer()
        _ = voiceKeyDown(c)
        #expect(voiceKeyUp(c) == [.notice("按住右 ⌘ 说话")])
        #expect(c.voiceHoldElapsed().isEmpty && c.voice == .off)
        // ⌘← with pinyin pending: a shortcut, no dictation; the pinyin stays as it is.
        let (d, _) = composer()
        type("zhongguo", d)
        _ = voiceKeyDown(d)
        _ = d.handleKeyDown(KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}", modifiers: .command))
        #expect(d.voiceHoldElapsed().isEmpty && d.voice == .off && d.engineState.isComposing && d.draft.isEmpty)
        // Another modifier joining in (⌘⇧, ⌘⌥) is a shortcut.
        let (e, _) = composer()
        _ = voiceKeyDown(e)
        _ = e.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [.command, .rightCommand, .shift], timestamp: 0)
        #expect(e.voiceHoldElapsed().isEmpty)
        // The key is no longer down when the timer fires (its release went unseen).
        let (f, _) = composer()
        _ = voiceKeyDown(f)
        #expect(f.voiceHoldElapsed(stillHeld: false).isEmpty && f.voice == .off)
        // Right ⌘ while left ⌘ is held is not a hold on its own, and the left ⌘ alone never dictates.
        let (g, _) = composer()
        let both = g.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [.command, .leftCommand, .rightCommand], timestamp: 0)
        #expect(both.isEmpty && g.voiceHoldElapsed().isEmpty)
        let (h, _) = composer()
        #expect(h.handleFlagsChanged(keyCode: VirtualKey.leftCommand, modifiers: [.command, .leftCommand], timestamp: 0).isEmpty)
        #expect(h.voiceHoldElapsed().isEmpty && h.handleFlagsChanged(keyCode: VirtualKey.leftCommand, modifiers: [], timestamp: 0.1).isEmpty)
        // A key the input method never saw (⌘C taken by the app's menu, ⌘Tab by the system), or a ⌘-click: no
        // dictation when the hold is up, and no hint when the key is let go.
        for used in [(key: true, pointer: false), (key: false, pointer: true)] {
            let (m, _) = composer()
            (m.keyPressedWithin, m.pointerUsedWithin) = ({ _ in used.key }, { _ in used.pointer })
            #expect(m.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [.command, .rightCommand], timestamp: 1)
                    == [.armVoice(delay: Composer.voiceArmDelay)])
            #expect(m.voiceHoldElapsed(now: 1.2).isEmpty && m.voice == .off)
            #expect(m.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [], timestamp: 1.3).isEmpty)
            let (q, _) = composer()
            q.keyPressedWithin = { _ in used.key }
            q.pointerUsedWithin = { _ in used.pointer }
            _ = q.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [.command, .rightCommand], timestamp: 1)
            #expect(q.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [], timestamp: 1.05).isEmpty)
        }
    }

    @Test func aShortcutOrAClickWhileRecordingDropsWhatWasRecorded() {
        // A key the input method never saw (a slow ⌘S the app's menu took) or a ⌘-click after dictation started: at the
        // release nothing is recorded, nothing goes in.
        for used in [(key: true, pointer: false), (key: false, pointer: true)] {
            let (c, _) = composer()
            _ = c.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [.command, .rightCommand], timestamp: 1)
            #expect(c.voiceHoldElapsed(now: 1.5).last == .startVoice(id: 1, language: .chinese))
            (c.keyPressedWithin, c.pointerUsedWithin) = ({ _ in used.key }, { _ in used.pointer })
            #expect(c.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [], timestamp: 3).first == .cancelVoice(id: 1))
            #expect(c.voice == .off && c.draft.isEmpty && c.markedText.isEmpty)
        }
        // Held alone throughout: what was heard goes in.
        let (d, _) = composer()
        _ = d.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [.command, .rightCommand], timestamp: 1)
        _ = d.voiceHoldElapsed(now: 1.5)
        #expect(d.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [], timestamp: 3) == [.stopVoice(id: 1), .showPanel])
    }

    @Test func thePointerMovedWhileTheKeyIsHeldStartsNoDictation() {
        // Aiming a ⌘-click: the pointer moves while right ⌘ is down.
        let (c, _) = composer()
        _ = c.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [.command, .rightCommand], timestamp: 1)
        var lookedBack: TimeInterval?
        #expect(c.voiceHoldElapsed(now: 1.5, pointerMoved: { lookedBack = $0; return true }).isEmpty && c.voice == .off)
        #expect(lookedBack == 0.5, "since the key went down")
        // Long enough to aim a click or reach a key: dictation waits most of half a second.
        #expect(Composer.voiceArmDelay >= 0.4)
    }

    @Test func aMissedReleaseStillStopsTheRecording() {
        // Left ⌘ goes down during dictation, right ⌘ is released, then left ⌘.
        let (c, _) = composer()
        _ = startDictation(c)
        #expect(c.handleFlagsChanged(keyCode: VirtualKey.leftCommand, modifiers: [.command, .leftCommand, .rightCommand], timestamp: 0).isEmpty)
        #expect(c.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [.command, .leftCommand], timestamp: 0)
                == [.stopVoice(id: 1), .showPanel])
        // The release itself was never delivered: the next modifier change without right ⌘ ends it.
        let (d, _) = composer()
        _ = startDictation(d)
        #expect(d.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 0)
                == [.stopVoice(id: 1), .showPanel])
        // Without device bits (older event sources) the Command flag decides.
        let (e, _) = composer()
        _ = e.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: .command, timestamp: 0)
        _ = e.voiceHoldElapsed()
        #expect(e.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [], timestamp: 0)
                == [.stopVoice(id: 1), .showPanel])
    }

    @Test func keysWhileListeningCancelTheRecording() {
        let (c, _) = composer()
        _ = startDictation(c)
        let r = c.handleKeyDown(k("n"))
        #expect(r.effects.first == .cancelVoice(id: 1) && r.handled)
        #expect(c.voice == .off && c.markedText == "n")
        let (d, _) = composer()
        _ = startDictation(d)
        #expect(d.handleKeyDown(escKey) == .consumed([.cancelVoice(id: 1), .updateMarkedText, .hidePanel]))
        let (o, _) = composer()
        _ = startDictation(o)
        let chord = o.handleKeyDown(k("c", mods: .command))  // a ⌘ shortcut with nothing pending reaches the app
        #expect(!chord.handled && chord.effects.first == .cancelVoice(id: 1))
    }

    @Test func aKeyBeforeTheFinalTranscriptKeepsWhatWasHeard() {
        let (c, _) = improveDraft()
        _ = startDictation(c)
        _ = c.voiceText("你好", id: 1)
        _ = voiceKeyUp(c)
        let r = c.handleKeyDown(spaceKey)
        #expect(r.effects.prefix(2) == [.cancelVoice(id: 1), .updateMarkedText])
        #expect(r.effects.contains(.startConversion(input: "你好", id: 1)))
        let (d, _) = composer()
        _ = startDictation(d)
        _ = d.voiceText("你好", id: 1)
        _ = voiceKeyUp(d)
        #expect(d.handleKeyDown(escKey).effects.first == .cancelVoice(id: 1))
        #expect(d.draft.isEmpty && d.phase == .idle)
    }

    @Test func englishDictationMakesAnEnglishDraftThatOneSpaceSends() {
        let (c, _) = improveDraft(english: true)
        type("ok", c)
        #expect(startDictation(c).last == .startVoice(id: 1, language: .english))
        _ = c.voiceText("this is", id: 1)
        #expect(c.markedText == "improve › ok this is")
        _ = voiceKeyUp(c)
        _ = c.voiceFinished("this is a blocker bug", id: 1)
        #expect(c.draft == "@improve ok this is a blocker bug" && c.isLatinDraft && c.spaceActs)
        #expect(c.handleKeyDown(spaceKey).effects.first == .startConversion(input: "ok this is a blocker bug", id: 1))
        // Typing right after an English transcript gets a separating space.
        let (d, _) = improveDraft(english: true)
        _ = startDictation(d)
        _ = voiceKeyUp(d)
        _ = d.voiceFinished("hello world", id: 1)
        type("and", d)
        #expect(d.draft == "@improve hello world and")
    }

    @Test func dictationConvertsPendingPinyinAndLeavesLevelTwo() {
        let (c, _) = improveDraft()
        type("nihao", c)
        _ = startDictation(c)
        #expect(c.draft == "@improve 你好" && c.markedText == "improve › 你好")
        _ = voiceKeyUp(c)
        _ = c.voiceFinished("吗", id: 1)
        #expect(c.draft == "@improve 你好吗")
        let (t, _) = translating()
        #expect(startDictation(t).prefix(1) == [.cancelConversion])
        #expect(!t.isLevelTwo && t.draft == "@improve 你好" && t.voice == .listening(id: 1, text: ""))
        // Without a command the pinyin goes in first, then what is said.
        let (p, _) = composer()
        type("nihao", p)
        #expect(commits(startDictation(p)) == ["你好"] && p.draft.isEmpty)
    }

    @Test func dictationWithoutACommandInsertsTheTranscript() {
        let (c, _) = composer()
        _ = startDictation(c)
        _ = voiceKeyUp(c)
        #expect(commits(c.voiceFinished("你好", id: 1)) == ["你好"])
        #expect(c.phase == .idle)
    }

    @Test func voiceOffNotReadyEmptyAndFailedResults() {
        let (c, _) = composer(voice: false)
        #expect(voiceKeyDown(c).isEmpty && c.voiceHoldElapsed().isEmpty && c.voice == .off)
        let (n, _) = composer()
        n.engine = nil
        #expect(voiceKeyDown(n).isEmpty)  // dictionaries not ready: no dictation either
        let (d, _) = composer()
        _ = startDictation(d)
        _ = voiceKeyUp(d)
        #expect(d.voiceFinished("  ", id: 1).last == .notice("没听清，再说一次"))
        #expect(d.phase == .idle)
        _ = startDictation(d)
        #expect(d.voiceFailed("没有麦克风权限", id: 2).last == .notice("没有麦克风权限"))
        #expect(d.voice == .off && d.phase == .idle)
        #expect(d.voiceText("迟到", id: 2).isEmpty)
        #expect(d.voiceFinished("迟到", id: 2).isEmpty)
    }

    @Test func focusLossKeepsWhatWasHeardAndShiftIsIgnoredWhileListening() {
        let (c, e) = composer()
        _ = startDictation(c)
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [.shift, .command, .rightCommand], timestamp: 10.1)
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [.command, .rightCommand], timestamp: 10.2)
        #expect(!e.ascii && c.voice == .listening(id: 1, text: ""))
        _ = c.voiceText("今天", id: 1)
        #expect(c.commitAll() == [.cancelVoice(id: 1), .hidePanel, .commit("今天")])
        #expect(c.voice == .off && c.phase == .idle)
        // Heard into a command not run yet: it goes with the command, nothing typed in (the owner, 2026-11-15).
        let (d, _) = improveDraft()
        type("wo", d)
        _ = d.handleKeyDown(spaceKey)
        _ = startDictation(d)
        _ = d.voiceText("今天", id: 1)
        #expect(d.commitAll() == [.cancelVoice(id: 1), .hidePanel, .updateMarkedText])
        #expect(d.voice == .off && d.phase == .idle && d.draft.isEmpty)
    }

    @Test func shiftSpaceInAnEnglishDraftIsASpace() {
        let (c, _) = improveDraft(english: true)
        _ = c.handleKeyDown(k("I", mods: .shift))
        let r = c.handleKeyDown(shiftSpace)  // Shift still down from the capital
        #expect(r.handled && c.draft == "@improve I ")
        // Nothing pending: the app's space, in English and in Chinese mode.
        let (d, _) = english()
        #expect(d.handleKeyDown(shiftSpace) == .passThrough)
        let (z, _) = composer()
        #expect(z.handleKeyDown(shiftSpace) == .passThrough && z.phase == .idle)
    }

    /// ⇧Space does exactly what Space does, whatever is pending and with every action key, and
    /// librime never gets Shift+space (a schema may bind it, e.g. to full-width).
    @Test func shiftSpaceIsSpace() {
        func improve(_ c: Composer, _ text: String) {
            _ = c.handleKeyDown(at)
            type("i", c)
            _ = c.handleKeyDown(tab)
            type(text, c)
        }
        func results(_ c: Composer) {
            improve(c, "nihao")
            _ = c.handleKeyDown(spaceKey)
            act(c)
        }
        let states: [(name: String, english: Bool, setUp: (Composer) -> Void)] = [
            ("nothing pending", false, { _ in }),
            ("nothing pending, English", true, { _ in }),
            ("pinyin", false, { type("nihao", $0) }),
            ("the palette", false, { _ = $0.handleKeyDown(at); type("q", $0) }),
            ("pinyin in a command", false, { improve($0, "nihao") }),
            ("a command", false, { improve($0, "nihao"); _ = $0.handleKeyDown(spaceKey) }),
            ("an English command", true, { improve($0, "ok") }),
            ("an English command after a space", true, { improve($0, "ok"); _ = $0.handleKeyDown(spaceKey) }),
            ("results", false, { results($0); _ = $0.receive(final, isFinal: true, id: 1) }),
            ("a failure", false, { results($0); _ = $0.fail("超时", id: 1) }),
            ("dictation", false, { improve($0, ""); _ = startDictation($0) }),
        ]
        for key in ActionKey.allCases {
            for state in states {
                let (c, engine) = composer(key: key)
                let (space, _) = composer(key: key)
                for each in [c, space] {
                    if state.english { each.setInputMode(.english) }
                    state.setUp(each)
                }
                engine.keys.removeAll()
                #expect(c.handleKeyDown(shiftSpace) == space.handleKeyDown(spaceKey), "\(key), \(state.name)")
                #expect(c.draft == space.draft && c.phase == space.phase && c.markedText == space.markedText,
                        "\(key), \(state.name): '\(c.markedText)' / '\(space.markedText)'")
                #expect(!engine.keys.contains { $0.keycode == RimeKey.space && $0.mask & RimeKey.shiftMask != 0 },
                        "\(key), \(state.name): \(engine.keys)")
            }
        }
    }

    @Test func versionsRepeatingTheOriginalAreHidden() {
        let (c, _) = translating()
        _ = c.receive(ConversionResult(versions: [CandidateLine("你好。"), CandidateLine("你好呀！"), CandidateLine("你好呀。")]),
                      isFinal: true, id: 1)
        #expect(c.choices.map(\.text) == ["你好", "你好呀！"])
        #expect(c.choices.map(\.label) == ["0", "1"])
        let (d, _) = translating()
        _ = d.receive(ConversionResult(versions: [CandidateLine("你好。")]), isFinal: true, id: 1)
        #expect(d.phase == .choosing && d.choices.count == 1)  // the model said it's fine as typed
    }

    // MARK: - Action key

    /// Left or right Option going down or up, as modifier changes report it (device bit included).
    func option(_ c: Composer, right: Bool = false, down: Bool, at time: Double) -> [Composer.Effect] {
        c.handleFlagsChanged(keyCode: right ? VirtualKey.rightOption : VirtualKey.leftOption,
                             modifiers: down ? [.option, right ? .rightOption : .leftOption] : [], timestamp: time)
    }

    /// An Option key pressed and released on its own; returns what the release does.
    func tapOption(_ c: Composer, right: Bool = false, at time: Double = 1) -> [Composer.Effect] {
        _ = option(c, right: right, down: true, at: time)
        return option(c, right: right, down: false, at: time + 0.1)
    }

    func startsConversion(_ effects: [Composer.Effect]) -> Bool {
        effects.contains { if case .startConversion = $0 { return true } else { return false } }
    }

    /// Presses the action key `c` is set to; returns what it does.
    @discardableResult
    func act(_ c: Composer) -> [Composer.Effect] {
        switch c.actionKey {
        case .enter: return c.handleKeyDown(enterKey).effects
        case .optionTap: return tapOption(c)
        case .optionSpace: return c.handleKeyDown(optionSpace).effects
        case .space: return c.handleKeyDown(spaceKey).effects
        case let .shortcut(key): return c.handleKeyDown(KeyEvent(keyCode: key.keyCode, characters: "", modifiers: key.modifiers)).effects
        }
    }

    @Test func returnIsTheDefault() {
        #expect(Composer().actionKey == .enter)
        #expect(Config.default.actionKey == .enter)
    }

    @Test func aRecordedActionKey() throws {
        // ⌃⏎ recorded: it runs the command; plain letters need ⌃, ⌥ or ⌘; Return, Space, ⌥Space keep their own handling.
        let control = try #require(ActionKey.recorded(keyCode: VirtualKey.returnKey, modifiers: .control, name: "⌃⏎"))
        #expect(control == .shortcut(KeyShortcut(keyCode: VirtualKey.returnKey, modifiers: .control, name: "⌃⏎")))
        #expect(ActionKey.recorded(keyCode: 0x26, modifiers: [], name: "J") == nil)
        #expect(ActionKey.recorded(keyCode: 0x26, modifiers: .shift, name: "⇧J") == nil)
        #expect(ActionKey.recorded(keyCode: 0x26, modifiers: .command, name: "⌘J") != nil)
        #expect(ActionKey.recorded(keyCode: 0x60, modifiers: [], name: "F5") != nil)
        #expect(ActionKey.recorded(keyCode: VirtualKey.returnKey, modifiers: [], name: "⏎") == .enter)
        #expect(ActionKey.recorded(keyCode: VirtualKey.space, modifiers: .option, name: "⌥Space") == .optionSpace)
        #expect(ActionKey.recorded(keyCode: VirtualKey.escape, modifiers: [], name: "⎋") == nil)
        // In the config: a name for the built-in keys, an object for a recorded one.
        let data = try JSONEncoder().encode(control)
        #expect(try JSONDecoder().decode(ActionKey.self, from: data) == control)
        #expect(try JSONDecoder().decode(ActionKey.self, from: Data(#""optionTap""#.utf8)) == .optionTap)
        // It runs an @ command.
        let (c, _) = improveDraft()
        c.actionKey = control
        type("nihao", c)
        #expect(startsConversion(act(c)))
    }

    @Test func withoutAnAtCommandItIsARegularInputMethod() {
        let (c, e) = composer(key: .enter)
        type("nihao", c)
        #expect(commits(c.handleKeyDown(spaceKey)) == ["你好"] && c.draft.isEmpty && c.phase == .idle)
        type("nihao", c)
        let raw = c.handleKeyDown(enterKey)  // Return while composing: the letters as typed, no AI
        #expect(commits(raw) == ["nihao"] && !raw.effects.contains { if case .startConversion = $0 { return true } else { return false } })
        #expect(c.handleKeyDown(enterKey) == .passThrough)  // nothing pending: the app's Return
        #expect(tapOption(c).isEmpty)
        // English letters and ⇧Space go straight to the app.
        e.ascii = true
        c.refreshEngineState()
        #expect(c.handleKeyDown(k("o")) == .passThrough && c.handleKeyDown(shiftSpace) == .passThrough)
        // Dictation inserts what was said.
        let (d, _) = composer(key: .enter)
        _ = startDictation(d)
        _ = voiceKeyUp(d)
        #expect(commits(d.voiceFinished("你好", id: 1)) == ["你好"] && d.phase == .idle)
    }

    @Test func atCommandsWorkInTheRegularInputMethod() {
        let (c, _) = composer(key: .enter)
        _ = c.handleKeyDown(at)
        type("q", c)
        _ = c.handleKeyDown(enterKey)  // picks @question
        type("nihao", c)
        #expect(c.markedText == "question › nihao" && c.draft == "@question ")  // shown without its "@"; nihao is pinyin
        #expect(c.handleKeyDown(enterKey).effects.first == .startCommand(.question, input: "你好", id: 1))
        _ = c.receive(ConversionResult(versions: [CandidateLine("你好是问候语。")]), isFinal: true, id: 1)
        #expect(commits(c.handleKeyDown(shiftEnterKey)) == ["你好是问候语。"])  // ⇧⏎ inserts an answer (0.7.3)
        // @improve is the translation; dictation fills a command.
        let (i, _) = composer(key: .enter)
        _ = i.handleKeyDown(at)
        type("i", i)
        _ = i.handleKeyDown(tab)
        _ = startDictation(i)
        _ = voiceKeyUp(i)
        _ = i.voiceFinished("我今天有点不舒服", id: 1)
        #expect(i.draft == "@improve 我今天有点不舒服")
        #expect(i.handleKeyDown(enterKey).effects.first == .startConversion(input: "我今天有点不舒服", id: 1))
    }

    /// Without an @ command nothing is ever sent, whatever the action key: picks and Return go into
    /// the text, the action key does nothing, and English and dictation go straight in.
    @Test func aPlainSentenceAndReturnNeverStartAConversion() {
        func sends(_ effects: [Composer.Effect]) -> Bool {
            effects.contains {
                switch $0 {
                case .startConversion, .startCommand, .search, .runInTerminal: return true
                default: return false
                }
            }
        }
        for key in ActionKey.allCases {
            let (c, e) = composer(key: key)
            var effects: [Composer.Effect] = []
            func press(_ event: KeyEvent) -> Composer.Response {
                let r = c.handleKeyDown(event)
                effects += r.effects
                return r
            }
            for word in ["wo", "jintian"] {
                type(word, c)
                _ = press(spaceKey)
            }
            _ = press(k(","))
            type("nihao", c)
            _ = press(enterKey)  // the letters as typed
            #expect(press(enterKey) == .passThrough, "\(key)")  // nothing pending: the app's Return
            #expect(act(c).isEmpty, "\(key)")  // nothing to run
            e.ascii = true
            c.refreshEngineState()
            #expect(press(k("o")) == .passThrough && press(enterKey) == .passThrough, "\(key)")
            e.ascii = false
            c.refreshEngineState()
            _ = startDictation(c)
            _ = voiceKeyUp(c)
            effects += c.voiceFinished("你好", id: 1)
            #expect(press(enterKey) == .passThrough, "\(key)")
            #expect(commits(effects) == ["我", "今天", "，", "nihao", "你好"], "\(key): \(commits(effects))")
            #expect(!sends(effects) && c.phase == .idle && c.draft.isEmpty, "\(key): \(effects)")
        }
    }

    let shiftReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .shift)

    @Test func returnRunsTheAction() {
        // On pinyin still being typed (converted first), and on a draft.
        let (c, _) = improveDraft(key: .enter)
        type("nihao", c)
        #expect(c.handleKeyDown(enterKey).effects.first == .startConversion(input: "你好", id: 1))
        // In the results it inserts the highlighted line; after a failure it asks again.
        _ = c.receive(final, isFinal: true, id: 1)
        #expect(commits(c.handleKeyDown(enterKey)) == ["Hi there."])
        let (d, _) = improveDraft(key: .enter)
        type("nihao", d)
        _ = d.handleKeyDown(spaceKey)
        _ = d.handleKeyDown(enterKey)
        _ = d.fail("超时", id: 1)
        #expect(d.handleKeyDown(enterKey).effects.first == .startConversion(input: "你好", id: 2))
        #expect(commits(d.handleKeyDown(k("0"))) == ["你好"])  // still streaming: 0 is always ready
        // An English draft is polished too.
        let (e, _) = improveDraft(key: .enter, english: true)
        type("ok", e)
        #expect(e.handleKeyDown(enterKey).effects.first == .startConversion(input: "ok", id: 1))
        // Nothing pending: Return is the app's.
        let (idle, _) = composer(key: .enter)
        #expect(idle.handleKeyDown(enterKey) == .passThrough)
    }

    @Test func shiftReturnInsertsAsTyped() {
        let (c, _) = improveDraft(key: .enter)
        type("nihao", c)
        _ = c.handleKeyDown(spaceKey)
        #expect(commits(c.handleKeyDown(shiftReturn)) == ["@improve 你好"] && c.phase == .idle)
        // An English command too (the key itself is used up).
        let (e, _) = improveDraft(key: .enter, english: true)
        type("ok", e)
        let r = e.handleKeyDown(shiftReturn)
        #expect(r.handled && commits(r) == ["@improve ok"])
        // With another action key, @ commands run on Return anyway.
        let (q, _) = composer(key: .optionTap)
        _ = q.handleKeyDown(at)
        type("q", q)
        _ = q.handleKeyDown(tab)
        type("nihao", q)
        #expect(q.handleKeyDown(enterKey).effects.first == .startCommand(.question, input: "你好", id: 1))
    }

    @Test func returnWhileDictatingSendsOnceRecognized() {
        // Right ⌘ is still down, so the key arrives as ⌘Return.
        let (c, _) = improveDraft(key: .enter)
        _ = startDictation(c)
        _ = c.voiceText("你好", id: 1)
        let commandReturn = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", modifiers: .command)
        #expect(c.handleKeyDown(commandReturn) == .consumed([.stopVoice(id: 1), .showPanel]) && c.actsAfterVoice)
        #expect(c.voiceFinished("你好吗", id: 1).first == .startConversion(input: "你好吗", id: 1))
    }

    @Test(MacTerms()) func messagesFollowTheInterfaceLanguage() {
        let (c, _) = composer()
        c.messages = .english
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: .shift, timestamp: 1)
        #expect(c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [], timestamp: 1.1).last == .notice("English"))
        let (d, _) = composer()
        d.messages = .english
        _ = d.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [.command, .rightCommand], timestamp: 1)
        #expect(d.handleFlagsChanged(keyCode: VirtualKey.rightCommand, modifiers: [], timestamp: 1.1) == [.notice("Hold right ⌘ to talk")])
        let (t, _) = translating()
        t.messages = .english
        _ = t.receive(.empty, isFinal: true, id: 1)
        #expect(t.phase == .failed("No result"))
        let n = Composer(engine: nil)
        n.messages = .english
        #expect(n.handleKeyDown(k("n")).effects == [.notice("Loading the dictionaries, one moment")])
    }

    @Test func optionSpaceActsAndSpaceStaysASpace() {
        let (c, _) = improveDraft(key: .optionSpace)
        type("nihao", c)
        _ = c.handleKeyDown(spaceKey)  // picks 你好
        #expect(c.draft == "@improve 你好" && !c.spaceActs)
        let r = c.handleKeyDown(spaceKey)
        #expect(r.handled && commits(r).isEmpty && c.draft == "@improve 你好 " && c.phase == .drafting)  // just a space
        #expect(c.handleKeyDown(optionSpace).effects == [.startConversion(input: "你好", id: 1), .updateMarkedText, .showPanel,
                                                      .commandUsed("improve")])
        #expect(c.phase == .translating(id: 1))
    }

    @Test func optionSpaceConvertsPinyinStillBeingTyped() {
        let (c, _) = improveDraft(key: .optionSpace)
        type("nihao", c)
        #expect(c.handleKeyDown(optionSpace).effects.first == .startConversion(input: "你好", id: 1))
        #expect(c.draft == "@improve 你好" && !c.engineState.isComposing)
        // A long input can take several picks (我, then 今天), like pressing Space until it's done.
        let (d, _) = improveDraft(key: .optionSpace)
        type("wojintian", d)
        #expect(d.engineState.candidates.first?.text == "我")
        #expect(d.handleKeyDown(optionSpace).effects.first == .startConversion(input: "我今天", id: 1))
        // Words already picked stay; the highlighted candidate is the one taken.
        let (e, _) = improveDraft(key: .optionSpace)
        type("wo", e)
        _ = e.handleKeyDown(spaceKey)
        type("nihao", e)
        _ = e.handleKeyDown(downKey)
        #expect(e.handleKeyDown(optionSpace).effects.first == .startConversion(input: "我拟好", id: 1))
    }

    @Test func optionSpaceWithNothingToSendReachesTheApp() {
        let (c, _) = composer(key: .optionSpace)
        #expect(c.handleKeyDown(optionSpace) == .passThrough)
    }

    @Test func optionSpaceInLevelTwoAcceptsLikeSpace() {
        let (c, _) = improveDraft(key: .optionSpace)
        type("nihao", c)
        _ = c.handleKeyDown(optionSpace)
        #expect(c.handleKeyDown(optionSpace) == .consumed())  // waits for the first line
        _ = c.receive(final, isFinal: true, id: 1)
        #expect(commits(c.handleKeyDown(optionSpace)) == ["Hi there."])
        let (d, _) = improveDraft(key: .optionSpace)
        type("nihao", d)
        _ = d.handleKeyDown(optionSpace)
        _ = d.fail("超时", id: 1)
        #expect(d.handleKeyDown(optionSpace).effects.first == .startConversion(input: "你好", id: 2))  // retry
        let (e, _) = improveDraft(key: .optionSpace)
        type("nihao", e)
        _ = e.handleKeyDown(optionSpace)
        _ = e.receive(final, isFinal: true, id: 1)
        #expect(commits(e.handleKeyDown(spaceKey)) == ["Hi there."])  // Space still inserts
    }

    @Test func optionSpaceInAnEnglishDraft() {
        let (c, _) = improveDraft(key: .optionSpace, english: true)
        type("ok", c)
        _ = c.handleKeyDown(spaceKey)
        _ = c.handleKeyDown(spaceKey)
        #expect(c.draft == "@improve ok  " && c.isLatinDraft && c.phase == .drafting)  // no double-Space trigger
        #expect(c.handleKeyDown(optionSpace).effects.first == .startConversion(input: "ok", id: 1))
    }

    @Test func spaceTranslatesOnlyWithTheSpaceKey() {
        for key in ActionKey.allCases {
            let (c, _) = improveDraft(key: key)
            type("nihao", c)
            _ = c.handleKeyDown(spaceKey)
            #expect(c.spaceActs == (key == .space), "\(key)")
        }
        // With the Space key, ⌥Space is an ordinary key (it types a no-break space).
        let (s, _) = improveDraft(key: .space)
        type("nihao", s)
        _ = s.handleKeyDown(spaceKey)
        #expect(!startsConversion(s.handleKeyDown(optionSpace).effects) && s.draft == "@improve 你好\u{A0}")
    }

    @Test func optionTapActs() {
        let (c, _) = improveDraft(key: .optionTap)
        type("nihao", c)  // pending pinyin is converted first
        #expect(tapOption(c).first == .startConversion(input: "你好", id: 1))
        _ = c.receive(final, isFinal: true, id: 1)
        #expect(commits(tapOption(c, at: 5)) == ["Hi there."])  // in level two a tap accepts
        // Space in the draft is a space, ⌥Space is not special; a tap of right ⌥ also sends (it never dictates).
        let (d, _) = improveDraft(key: .optionTap)
        type("nihao", d)
        _ = d.handleKeyDown(spaceKey)
        _ = d.handleKeyDown(spaceKey)
        #expect(d.draft == "@improve 你好 " && d.phase == .drafting)
        #expect(option(d, right: true, down: true, at: 1).isEmpty)
        #expect(option(d, right: true, down: false, at: 1.1).first == .startConversion(input: "你好", id: 1))
        #expect(d.voiceHoldElapsed().isEmpty && d.voice == .off)
    }

    @Test(MacTerms()) func whatIsNotAnOptionTap() {
        let (c, _) = improveDraft(key: .optionTap)
        type("nihao", c)
        // An ⌥-click or ⌥-drag.
        c.pointerUsedWithin = { _ in true }
        #expect(tapOption(c).isEmpty)
        c.pointerUsedWithin = { _ in false }
        // Held too long.
        _ = option(c, down: true, at: 1)
        #expect(option(c, down: false, at: 2).isEmpty)
        // An ⌥ shortcut: a key in between (⌥←).
        _ = option(c, down: true, at: 3)
        _ = c.handleKeyDown(KeyEvent(keyCode: VirtualKey.left, characters: "\u{F702}", modifiers: .option))
        #expect(option(c, down: false, at: 3.1).isEmpty)
        // Another modifier in between (⌥⇧).
        _ = option(c, down: true, at: 4)
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [.option, .leftOption, .shift], timestamp: 4.03)
        _ = c.handleFlagsChanged(keyCode: VirtualKey.leftShift, modifiers: [.option, .leftOption], timestamp: 4.06)
        #expect(option(c, down: false, at: 4.1).isEmpty)
        // Both Option keys.
        _ = option(c, down: true, at: 5)
        _ = c.handleFlagsChanged(keyCode: VirtualKey.rightOption, modifiers: [.option, .leftOption, .rightOption], timestamp: 5.03)
        _ = c.handleFlagsChanged(keyCode: VirtualKey.rightOption, modifiers: [.option, .leftOption], timestamp: 5.06)
        #expect(option(c, down: false, at: 5.1).isEmpty)
        #expect(c.phase == .drafting && c.engineState.isComposing)
        // Nothing pending: neither ⌥ does anything (the voice hint is the right ⌘'s).
        let (d, _) = composer(key: .optionTap)
        #expect(tapOption(d).isEmpty)
        #expect(tapOption(d, right: true).isEmpty)
        // With the other action keys a tap does nothing.
        for key in [ActionKey.optionSpace, .space] {
            let (e, _) = improveDraft(key: key)
            type("nihao", e)
            #expect(tapOption(e).isEmpty && e.phase == .drafting, "\(key)")
        }
    }

    @Test func actionKeyDuringDictationSendsOnceTheTranscriptIsFinal() {
        // The action key while still holding the voice key: the recording stops; the sentence goes with the final
        // transcript. (⌥Space here as the composer takes it; on the Mac, right ⌘ held, ⌘Return is the one to press.)
        let (c, _) = improveDraft(key: .optionSpace)
        type("wo", c)
        _ = c.handleKeyDown(spaceKey)
        _ = startDictation(c)
        _ = c.voiceText("今天", id: 1)
        #expect(c.handleKeyDown(optionSpace) == .consumed([.stopVoice(id: 1), .showPanel]))
        #expect(c.voice == .finishing(id: 1, text: "今天") && c.actsAfterVoice)
        #expect(voiceKeyUp(c).isEmpty)  // releasing the key afterwards changes nothing
        #expect(c.voiceFinished("今天有点不舒服", id: 1).first == .startConversion(input: "我今天有点不舒服", id: 1))
        #expect(c.phase == .translating(id: 1) && !c.actsAfterVoice)

        // Released first, then an Option tap while the transcript is still being finished.
        let (d, _) = improveDraft(key: .optionTap)
        _ = startDictation(d)
        _ = voiceKeyUp(d)
        #expect(tapOption(d, at: 3) == [.showPanel] && d.actsAfterVoice)
        #expect(d.voiceFinished("你好", id: 1).first == .startConversion(input: "你好", id: 1))

        // Another key before the transcript arrives: nothing is sent, the key continues the sentence.
        let (e, _) = improveDraft(key: .optionSpace)
        _ = startDictation(e)
        _ = e.voiceText("你好", id: 1)
        _ = e.handleKeyDown(optionSpace)
        #expect(!startsConversion(e.handleKeyDown(k("m")).effects))
        #expect(e.draft == "@improve 你好" && e.markedText == "improve › 你好m" && !e.actsAfterVoice)

        // Esc, a failure or nothing heard: nothing is sent.
        let (f, _) = improveDraft(key: .optionSpace)
        _ = startDictation(f)
        _ = f.handleKeyDown(optionSpace)
        _ = f.handleKeyDown(escKey)
        #expect(f.voice == .off && !f.actsAfterVoice && f.draft == "@improve ")
        _ = startDictation(f)
        _ = f.handleKeyDown(optionSpace)
        #expect(f.voiceFailed("没有麦克风权限", id: 2).last == .notice("没有麦克风权限") && !f.actsAfterVoice)
        _ = startDictation(f)
        _ = f.handleKeyDown(optionSpace)
        #expect(f.voiceFinished(" ", id: 3).last == .notice("没听清，再说一次") && f.draft == "@improve ")
    }

    // MARK: - @ commands

    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")

    /// A composer (action key: a tap of ⌥) with "@" typed.
    func palette(_ query: String = "", english: Bool = false) -> (Composer, FakeEngine) {
        let (c, e) = composer(key: .optionTap)
        if english { c.setInputMode(.english) }
        _ = c.handleKeyDown(at)
        type(query, c)
        return (c, e)
    }

    @Test func atStartsTheCommandPalette() {
        let (c, _) = composer(key: .optionTap)
        #expect(c.handleKeyDown(at) == .consumed([.updateMarkedText, .showPanel]))
        #expect(c.draft == "@" && c.markedText == "@" && c.paletteQuery == "" && c.wantsPanel)
        #expect(Array(c.paletteVisible) == [.improve, .translate, .question, .agent, .open] && c.paletteMatches.count == 14)
        // One @: the letters right after the key are composed as pinyin and searched as names at once.
        type("q", c)
        #expect(c.paletteMatches == [.question] && c.markedText == "q" && c.draft == "@" && c.engineState.preedit == "q")
        #expect(c.oneAtRows.first == .command(.question))
        #expect(c.handleKeyDown(tab).effects == [.updateMarkedText, .showPanel])
        #expect(c.draft == "@question " && c.paletteQuery == nil && c.draftCommand == .question)
        // The action key picks too; the whole name and Space write it, as "@name "; ↑↓ move the highlight.
        let (s, _) = palette("agent")
        _ = s.handleKeyDown(spaceKey)
        #expect(s.draft == "@agent ")
        // A space after a part of a name is a space, and a digit is text (one @): neither picks a command.
        let (p, _) = palette("ag", english: true)
        _ = p.handleKeyDown(spaceKey)
        #expect(p.draft == "@ag " && p.draftCommand == nil)
        let (d, _) = palette()
        _ = d.handleKeyDown(k("5"))
        #expect(d.draft == "@5" && d.draftCommand == nil)
        let (t, _) = palette("o")
        _ = tapOption(t)
        #expect(t.draft == "@open " && t.phase == .drafting)
        let (a, _) = palette()
        _ = a.handleKeyDown(downKey)
        #expect(a.oneAtHighlighted == 1)
        _ = a.handleKeyDown(upKey)
        _ = a.handleKeyDown(upKey)
        #expect(a.oneAtHighlighted == 13 && a.oneAtFirstVisible == 7)  // around to the last, scrolled to it
        _ = a.handleKeyDown(upKey)
        _ = a.handleKeyDown(upKey)
        _ = a.handleKeyDown(upKey)
        _ = a.handleKeyDown(upKey)
        _ = a.handleKeyDown(tab)
        #expect(a.draft == "@tasks ")
    }

    @Test func atMentionsStillReachTheApp() {
        // A letter no command starts with is one @'s text (pinyin as usual); a mention is the name then Esc, which puts
        // it in as typed, the "@" with it.
        let (c, e) = palette()
        let r = c.handleKeyDown(k("z"))
        #expect(commits(r).isEmpty && r.handled && e.input == "z" && c.draft == "@")
        #expect(commits(c.handleKeyDown(escKey)) == ["@z"] && c.draft.isEmpty && e.input.isEmpty)
        // In English mode the letters stay in the text as typed, and go in with Esc.
        let (d, _) = palette("ag", english: true)
        let r2 = d.handleKeyDown(k("x"))
        #expect(commits(r2).isEmpty && r2.handled && d.draft == "@agx")
        #expect(commits(d.handleKeyDown(escKey)) == ["@agx"] && d.draft.isEmpty)
        let (o, _) = palette(english: true)
        let r3 = o.handleKeyDown(k("w"))  // in no command's name ("j" is in @js, "k" in @tasks)
        #expect(commits(r3).isEmpty && o.draft == "@w")
        #expect(commits(o.handleKeyDown(escKey)) == ["@w"])
        // "@ " is just an at sign and a space; Return picks the highlighted command, after "@" alone too (the first); Esc
        // leaves "@…" as typed; ⌫ removes it.
        let (s, _) = palette()
        #expect(commits(s.handleKeyDown(spaceKey)) == ["@"])
        let (n, _) = palette("que")
        #expect(commits(n.handleKeyDown(enterKey)).isEmpty && n.draft == "@question ")  // Return picks, like Tab
        let (lone, _) = palette()
        let first = lone.oneAtRows.first?.command?.name ?? "-"
        #expect(commits(lone.handleKeyDown(enterKey)).isEmpty && lone.draft == "@\(first) ", "\(lone.draft)")
        let (x, _) = palette("que", english: true)
        #expect(commits(x.handleKeyDown(escKey)) == ["@que"] && x.draft.isEmpty)
        let (b, _) = palette("q")
        _ = b.handleKeyDown(backspaceKey)
        #expect(b.draft == "@")
        #expect(b.handleKeyDown(backspaceKey).effects == [.updateMarkedText, .hidePanel] && b.phase == .idle)
        // "@" inside a command offers the commands that run in a text (@js); a letter none of them
        // starts with leaves the "@" as text (a mention). After words already inserted it opens the commands.
        let (m, me) = improveDraft(key: .optionTap)
        type("nihao", m)
        _ = m.handleKeyDown(spaceKey)
        _ = m.handleKeyDown(at)
        #expect(m.draft == "@improve 你好@" && m.paletteQuery == "")
        type("x", m)
        #expect(m.draft == "@improve 你好@" && m.paletteQuery == nil && me.input == "x")
        // A name after "@" in Chinese mode (「@lisi」 for @李四): the letters are pinyin after the "@"; picked, then Esc,
        // the name goes in with the "@".
        let (name, ne) = palette("l")
        #expect(name.paletteQuery == "l")
        #expect(commits(name.handleKeyDown(k("i")).effects).isEmpty)
        type("si", name)
        #expect(name.draft == "@" && ne.input == "lisi")
        ne.dictionary["lisi"] = ["李四"]
        _ = name.handleKeyDown(spaceKey)
        #expect(name.draft == "@李四" && commits(name.handleKeyDown(escKey)) == ["@李四"])
        // In English mode it stays "@li…" as typed.
        let (en, _) = palette("l", english: true)
        #expect(commits(en.handleKeyDown(k("i")).effects).isEmpty && en.draft == "@li")
        #expect(commits(en.handleKeyDown(escKey)) == ["@li"])
        let (w, _) = composer(key: .optionTap)
        type("nihao", w)
        #expect(commits(w.handleKeyDown(spaceKey)) == ["你好"])
        #expect(w.handleKeyDown(at) == .consumed([.updateMarkedText, .showPanel]) && w.paletteQuery == "")
    }

    @Test func commandDraftsGoToTheirCommand() {
        func send(_ name: String, _ pinyin: String) -> (Composer, [Composer.Effect]) {
            let (c, _) = palette(name)
            _ = c.handleKeyDown(tab)
            type(pinyin, c)
            return (c, tapOption(c, at: 5))
        }
        #expect(send("q", "nihao").1.first == .startCommand(.question, input: "你好", id: 1))
        let (claude, terminal) = send("ag", "nihao")
        #expect(terminal.contains(.runInTerminal(prompt: "你好")) && commits(terminal).isEmpty)
        #expect(claude.phase == .idle && claude.markedText.isEmpty && !claude.isLevelTwo)  // the session has its own window
        let (open, search) = send("o", "nihao")
        #expect(search.first == .search(query: "nihao", id: 1))  // @open takes letters as typed (file names, paths)
        #expect(open.engineState.isAsciiMode)
        #expect(send("i", "nihao").1.first == .startConversion(input: "你好", id: 1))  // @improve: the default
        let (marked, _) = send("q", "nihao")
        #expect(marked.markedText == "question › 你好" && marked.activeCommand == .question)
        // Nothing after the command: a hint, no request, the clipboard not read.
        let (e, _) = palette("q")
        _ = e.handleKeyDown(tab)
        #expect(tapOption(e) == [.notice("在命令后面写上内容")] && !e.isLevelTwo)
    }

    @Test func customCommandsGoToTheirCommand() {
        let python = CustomCommand(name: "python", type: .run, argv: ["python3", "-c", "{input}"])
        let respond = CustomCommand(name: "respond", type: .prompt, prompt: "Write a reply.")
        let sh = CustomCommand(name: "sh", type: .terminal, argv: ["zsh", "-c", "{input}"])
        let catalog = Command.catalog([python, respond, sh])
        func start(_ name: String) -> Composer {
            let (c, _) = composer(key: .optionTap)
            c.commands = catalog
            _ = c.handleKeyDown(at)
            type(name, c)
            _ = c.handleKeyDown(tab)
            return c
        }
        // The palette offers them after the built-in ones.
        let (p, _) = composer(key: .optionTap)
        p.commands = catalog
        _ = p.handleKeyDown(at)
        // At most five: the first built-in ones (nothing used yet).
        #expect(p.paletteVisible.map(\.name) == ["improve", "translate", "question", "agent", "open"])
        // @python: code is typed as letters, the program runs, and Chinese comes back after.
        let py = start("pyt")
        #expect(py.draft == "@python " && py.engineState.isAsciiMode)
        type("print(1)", py)
        let run = tapOption(py, at: 5)
        #expect(run.first == .startRun(catalog.first { $0.name == "python" }!, input: "print(1)", id: 1) && py.activeCommand?.kind == .run)
        #expect(py.receive(ConversionResult(versions: [CandidateLine("1")]), isFinal: true, id: 1) == [.showPanel])
        #expect(py.choices.map(\.kind) == [.original, .answer] && py.highlighted == 1)
        #expect(commits(py.handleKeyDown(spaceKey)) == ["1"] && !py.engineState.isAsciiMode)
        // A prompt command goes to the model like @question, typed in pinyin.
        let r = start("resp")  // "r" alone is @reply first, "res" @respond
        #expect(!r.engineState.isAsciiMode)
        type("nihao", r)
        #expect(tapOption(r, at: 5).first == .startCommand(catalog.first { $0.name == "respond" }!, input: "你好", id: 1))
        // A terminal command starts its window with the text as one argument; nothing is inserted.
        let t = start("sh")  // "s" alone is @settings first
        type("ls", t)
        let terminal = tapOption(t, at: 5)
        #expect(terminal.contains(.launchInTerminal(argv: ["zsh", "-c", "ls"])) && commits(terminal).isEmpty && !t.isLevelTwo)
        let refused = start("sh")
        type("ls", refused)
        refused.secureInputActive = { true }
        #expect(!tapOption(refused, at: 5).contains { if case .launchInTerminal = $0 { return true } else { return false } })
    }

    @Test func commandsKnowTheirProgram() {
        let python = CustomCommand(name: "python", type: .run, argv: ["python3", "-c", "{input}"])
        let respond = CustomCommand(name: "respond", type: .prompt, prompt: "Write a reply.")
        #expect(Command.catalog([python, respond]).map(\.program)
            == [nil, nil, nil, "claude", nil, nil, nil, nil, nil, nil, nil, "/System/Applications/Messages.app", nil, nil,
                "python3", nil])  // a run command needs its argv[0] (Settings' example @py: python3)
    }

    @Test func theListPutsWhatIsRunMostFirst() {
        let catalog = Command.catalog(["respond", "sh"].map { CustomCommand(name: $0, type: .prompt, prompt: "x") })
        let (c, _) = composer(key: .optionTap)
        c.commands = catalog
        // Running @js counts it, and says so to the controller (which keeps it).
        _ = c.handleKeyDown(at)
        type("js", c)
        _ = c.handleKeyDown(tab)
        type("nihao", c)
        #expect(tapOption(c, at: 5).contains(.commandUsed("js")))
        #expect(c.commandUsage.score("js") > 0)
        // Next time "@" lists it first, highlighted: Tab picks it.
        let (d, _) = composer(key: .optionTap)
        d.commands = catalog
        d.commandUsage = c.commandUsage
        _ = d.handleKeyDown(at)
        #expect(d.oneAtVisible.prefix(5).map { $0.command?.name } == ["js", "improve", "translate", "question", "agent"])
        _ = d.handleKeyDown(tab)
        #expect(d.draft == "@js ")
        // A command beyond the five is found by its letters.
        let (e, _) = composer(key: .optionTap)
        e.commands = catalog
        _ = e.handleKeyDown(at)
        type("s", e)
        #expect(e.paletteMatches.map(\.name) == ["settings", "stats", "sh", "translate", "question", "js", "tasks", "imessage",
                                              "reportissue", "respond"])  // names starting with s first
        // Picking from the list doesn't count: only running does.
        _ = e.handleKeyDown(tab)
        #expect(e.commandUsage.score("sh") == 0)
    }

    @Test func theListComesBackInsideATextForCommandsThatRunThere() {
        let catalog = Command.catalog([CustomCommand(name: "respond", type: .prompt, prompt: "x"),
                                       CustomCommand(name: "stock", type: .run, argv: ["stock", "{input}"])])
        func started() -> (Composer, FakeEngine) {
            let (c, e) = composer(key: .enter)
            c.commands = catalog
            _ = c.handleKeyDown(at)
            type("resp", c)
            _ = c.handleKeyDown(tab)
            type("nihao", c)
            _ = c.handleKeyDown(spaceKey)
            _ = c.handleKeyDown(at)
            return (c, e)
        }
        let (c, e) = started()
        #expect(c.draft == "@respond 你好@" && c.paletteQuery == "")
        #expect(c.paletteMatches.map(\.name) == ["js", "stock"])  // only what runs inside a text
        type("st", c)
        #expect(c.draft == "@respond 你好@st" && c.paletteMatches.map(\.name) == ["stock"])
        _ = c.handleKeyDown(tab)
        #expect(c.draft == "@respond 你好@stock " && e.ascii)  // letters for the symbol
        type("AAPL", c)
        _ = c.handleKeyDown(spaceKey)
        #expect(c.draft == "@respond 你好@stock AAPL " && !e.ascii)  // Chinese again for the rest
        type("nihao", c)
        _ = c.handleKeyDown(spaceKey)
        #expect(c.draft == "@respond 你好@stock AAPL 你好")
        #expect(c.paletteQuery == nil)

        // Esc takes back only the "@…"; a letter no such command starts with is pinyin as usual.
        let (d, _) = started()
        type("s", d)
        _ = d.handleKeyDown(escKey)
        #expect(d.draft == "@respond 你好")
        let (f, g) = started()
        type("wo", f)
        #expect(f.draft == "@respond 你好@" && g.input == "wo")
    }

    /// Slack turns an "@…" being typed into a mention and takes the composition: the text shown while
    /// typing has no command "@", and a taken composition starts over instead of showing up twice.
    @Test func noAtForSlackToTurnIntoAMention() {
        let catalog = Command.catalog([CustomCommand(name: "stock", type: .run, argv: ["stock", "{input}"])])
        let (c, _) = composer(key: .enter)
        c.commands = catalog
        _ = c.handleKeyDown(at)
        #expect(c.markedText == "@")  // alone it may be a mention
        type("imp", c)
        #expect(c.markedText == "imp" && c.markedCursor == 3)  // picking a command
        _ = c.handleKeyDown(tab)
        #expect(c.markedText == "improve › " && c.markedCursor == 10)
        _ = c.handleKeyDown(backspaceKey)  // back to the name: still no "@"
        #expect(c.draft == "@improve" && c.markedText == "improve")
        _ = c.handleKeyDown(tab)
        type("nihao", c)
        #expect(c.markedText == "improve › nihao")
        _ = c.handleKeyDown(spaceKey)
        // A command inside the text, and a mention there (full-width: no mention list, sent as typed).
        _ = c.handleKeyDown(at)
        type("st", c)
        #expect(c.markedText == "improve › 你好st")
        _ = c.handleKeyDown(tab)
        type("AAPL", c)
        _ = c.handleKeyDown(spaceKey)
        _ = c.handleKeyDown(at)
        type("bob", c)  // pinyin again after the symbol
        #expect(c.draft == "@improve 你好@stock AAPL @")
        #expect(c.markedText == "improve › 你好stock › AAPL ＠bob")
    }

    @Test func aCancelledCompositionStartsOver() {
        // The app cancelled the composition: the composer forgets the draft, nothing inserted, nothing sent, the panel hidden.
        let (c, e) = composer(key: .enter)
        _ = c.handleKeyDown(at)
        type("q", c)
        _ = c.handleKeyDown(tab)
        type("nihao", c)
        let effects = c.appTookMarkedText()
        #expect(effects == [.hidePanel] && commits(effects).isEmpty)
        #expect(c.draft.isEmpty && c.markedText.isEmpty && c.phase == .idle && e.input.isEmpty)
        // During a request it is cancelled.
        let (t, _) = translating()
        #expect(t.appTookMarkedText() == [.cancelConversion, .hidePanel] && t.phase == .idle)
    }

    /// All the commands are in the list, seven shown at a time (one @): the highlight scrolls the rest into view.
    @Test func theListScrolls() {
        let catalog = Command.catalog(["alpha", "bravo", "charlie"].map { CustomCommand(name: $0, type: .prompt, prompt: "x") })
        func names(_ rows: some Sequence<OneAt.Action>) -> [String?] { rows.map { $0.command?.name } }
        let (c, _) = composer(key: .optionTap)
        c.commands = catalog
        _ = c.handleKeyDown(at)
        #expect(c.oneAtRows.count == 17 && c.oneAtVisible.count == 7 && c.oneAtFirstVisible == 0)
        for _ in 0..<7 { _ = c.handleKeyDown(downKey) }  // past the seventh: scrolls by one
        #expect(c.oneAtHighlighted == 7 && c.oneAtFirstVisible == 1)
        #expect(names(c.oneAtVisible) == ["translate", "question", "agent", "open", "reply", "note", "reminder"])
        _ = c.choose(index: 1)  // the second row shown, not the second command
        #expect(c.draft == "@question ")
        // The wheel stops at the ends; a click picks among the rows shown.
        let (d, _) = composer(key: .optionTap)
        d.commands = catalog
        _ = d.handleKeyDown(at)
        #expect(d.scrollPalette(by: 100) == [.showPanel] && d.oneAtHighlighted == 16 && d.oneAtFirstVisible == 10)
        #expect(names(d.oneAtVisible) == ["settings", "imessage", "reportissue", "stats", "alpha", "bravo", "charlie"])
        _ = d.scrollPalette(by: -2)
        #expect(d.oneAtHighlighted == 14 && d.oneAtFirstVisible == 10)  // still in view: no scrolling
        _ = d.choose(index: 4)
        #expect(d.draft == "@alpha ")
        // Typing letters starts again at the top.
        let (e, _) = composer(key: .optionTap)
        e.commands = catalog
        _ = e.handleKeyDown(at)
        for _ in 0..<8 { _ = e.handleKeyDown(downKey) }
        type("a", e)
        #expect(e.oneAtHighlighted == 0 && e.oneAtFirstVisible == 0 && e.oneAtRows.first == .command(.agent))
    }

    @Test func claudeIsNotStartedWhileSecureInputIsOn() {
        let (c, _) = palette("ag")
        _ = c.handleKeyDown(tab)
        type("nihao", c)
        c.secureInputActive = { true }
        // Nothing goes to Claude Code; the text (pinyin converted) stays to be sent later or inserted.
        let refused = tapOption(c, at: 5)
        #expect(refused.contains(.notice("系统安全输入已开启（密码框或锁屏），没有打开 Claude Code")))
        #expect(refused.contains(.updateMarkedText) && !refused.contains(.runInTerminal(prompt: "你好")))
        #expect(c.markedText == "agent › 你好" && c.draft == "@agent 你好" && !c.isLevelTwo)
        c.secureInputActive = { false }
        #expect(tapOption(c, at: 7).contains(.runInTerminal(prompt: "你好")))
    }

    @Test func answersAreInsertedLikeVersions() {
        let (c, _) = palette("q")
        _ = c.handleKeyDown(tab)
        type("nihao", c)
        _ = tapOption(c)
        // An @question conversation (0.6.4): one row per round's answer, the latest selected; no row 0.
        #expect(c.choices.map(\.kind) == [.answer] && c.highlighted == 0)
        _ = c.receive(ConversionResult(versions: [CandidateLine("你好的意思", isComplete: false)]), isFinal: false, id: 1)
        // Still streaming: nothing inserted, the answer goes on (as at any round).
        #expect(commits(c.handleKeyDown(enterKey)).isEmpty && c.phase == .translating(id: 1))
        _ = c.receive(ConversionResult(versions: [CandidateLine("“你好”是问候语。")]), isFinal: true, id: 1)
        #expect(c.phase == .choosing && c.choices.map(\.kind) == [.answer])
        #expect(c.chatRounds.first?.question == "你好")  // the question, without "@question"
        #expect(commits(c.handleKeyDown(shiftEnterKey)) == ["“你好”是问候语。"])
        // 0 inserts the question; without an answer the request failed.
        let (d, _) = palette("q")
        _ = d.handleKeyDown(tab)
        type("nihao", d)
        _ = tapOption(d)
        _ = d.receive(.empty, isFinal: true, id: 1)
        #expect(d.phase == .failed("没有得到结果"))
        #expect(commits(d.handleKeyDown(enterKey)) == ["你好"])
    }

    /// The next question typed while the first answer comes in goes with that answer when it fails (or brings nothing):
    /// the failure shows as before, with no line and no pinyin left composing.
    @Test func aFirstAnswerFailingTakesTheQuestionTypedMeanwhile() {
        for failure in [true, false] {
            let (c, _) = palette("q")
            _ = c.handleKeyDown(tab)
            type("nihao", c)
            _ = tapOption(c)
            _ = c.receive(ConversionResult(versions: [CandidateLine("你好的", isComplete: false)]), isFinal: false, id: 1)
            type("wo", c)
            _ = c.handleKeyDown(spaceKey)
            type("shi", c)
            #expect(c.refineText == "我" && c.engineState.isComposing && c.refineLine == "我shi")
            _ = failure ? c.fail("出错了", id: 1) : c.receive(.empty, isFinal: true, id: 1)
            #expect(c.phase == .failed(failure ? "出错了" : "没有得到结果"))
            #expect(c.refineText.isEmpty && !c.engineState.isComposing && c.refineLine == nil)
            // ⏎ then inserts the question as before.
            #expect(commits(c.handleKeyDown(enterKey)) == ["你好"])
        }
    }

    @Test func openPicksAFileWithoutInsertingText() {
        let calculator = SearchResult(name: "Calculator", path: "/System/Applications/Calculator.app")
        let (c, _) = palette("o", english: true)
        _ = c.handleKeyDown(tab)
        type("calculate", c)
        #expect(tapOption(c).first == .search(query: "calculate", id: 1))
        #expect(c.receiveSearch([calculator, SearchResult(name: "calc.txt", path: "/tmp/calc.txt")], id: 1) == [.showPanel])
        #expect(c.choices.map(\.label) == ["1", "2"] && c.highlighted == 0)
        let r = c.handleKeyDown(spaceKey)
        #expect(r.effects.last == .open(path: calculator.path) && commits(r).isEmpty)
        #expect(c.phase == .idle && c.draft.isEmpty && c.markedText.isEmpty)
        // A digit picks; nothing found is a failure; stale results are ignored.
        let (d, _) = palette("o", english: true)
        _ = d.handleKeyDown(tab)
        type("calculate", d)
        _ = tapOption(d)
        _ = d.handleKeyDown(escKey)
        #expect(d.receiveSearch([calculator], id: 1).isEmpty && d.phase == .drafting)
        _ = tapOption(d, at: 9)
        _ = d.receiveSearch([calculator, SearchResult(name: "calc.txt", path: "/tmp/calc.txt")], id: 2)
        #expect(d.handleKeyDown(k("2")).effects.last == .open(path: "/tmp/calc.txt"))
        let (n, _) = palette("o", english: true)
        _ = n.handleKeyDown(tab)
        type("zzz", n)
        _ = tapOption(n)
        _ = n.receiveSearch([], id: 1)
        #expect(n.phase == .failed("没有找到"))
    }

    @Test func holdingRightCommandInThePaletteDictatesTheCommand() {
        let (c, _) = palette("q")
        _ = startDictation(c)
        #expect(c.draft == "@question ")
        _ = voiceKeyUp(c)
        _ = c.voiceFinished("什么是量子计算", id: 1)
        #expect(c.draft == "@question 什么是量子计算")
        #expect(tapOption(c, at: 5).first == .startCommand(.question, input: "什么是量子计算", id: 1))
    }

    @Test func openShowsResultsAsYouTypeAndCompletesPaths() {
        let documents = SearchResult(name: "Documents", path: "/Users/me/Documents", isFolder: true)
        let report = SearchResult(name: "report.pdf", path: "/Users/me/Documents/report.pdf")
        let (c, _) = composer(key: .enter)
        _ = c.handleKeyDown(at)
        type("o", c)
        _ = c.handleKeyDown(tab)
        #expect(c.engineState.isAsciiMode && c.liveQuery == nil)  // letters for the path, nothing typed yet
        type("~/Doc", c)
        #expect(c.liveQuery == "~/Doc" && c.currentLiveResults.isEmpty)
        #expect(c.receiveLive([documents], for: "~/Do").isEmpty)  // stale: the text has changed since
        #expect(c.receiveLive([documents, report], for: "~/Doc") == [.showPanel])
        _ = c.handleKeyDown(downKey)
        #expect(c.liveHighlight == 1)
        _ = c.handleKeyDown(upKey)
        // Tab: the highlighted path replaces what was typed; a folder's ends in "/", which lists it.
        #expect(c.handleKeyDown(tab).effects == [.updateMarkedText, .showPanel])
        // The folder itself first, its entries below it as the search lists them.
        #expect(c.draft == "@open /Users/me/Documents/" && c.currentLiveResults == [documents])
        _ = c.receiveLive([report], for: "/Users/me/Documents/")
        #expect(c.currentLiveResults == [documents, report])
        // ⌘C copies the highlighted path and keeps everything; ⏎ (the action key) opens it: the folder, as nothing moved.
        let copy = c.handleKeyDown(KeyEvent(keyCode: 0x08, characters: "c", modifiers: .command))
        #expect(copy.effects.first == .copy(documents.path) && copy.handled && c.draft == "@open /Users/me/Documents/")
        _ = c.handleKeyDown(downKey)
        #expect(c.handleKeyDown(KeyEvent(keyCode: 0x08, characters: "c", modifiers: .command)).effects.first == .copy(report.path))
        _ = c.handleKeyDown(upKey)
        let open = c.handleKeyDown(enterKey)
        #expect(open.effects.last == .open(path: documents.path) && commits(open).isEmpty && c.phase == .idle)
        #expect(!c.engineState.isAsciiMode)  // back to Chinese once @open is done
        // Esc on the way also brings Chinese back.
        let (d, _) = palette("o")
        _ = d.handleKeyDown(tab)
        _ = d.handleKeyDown(escKey)
        #expect(!d.engineState.isAsciiMode && d.draft.isEmpty)
    }

    /// The folder Tab went into is first for that text only while that draft lasts (review of PR #162): Esc and a new
    /// `@open` with the same path typed lists what the search finds, no folder row left over.
    @Test func theFolderTabWentIntoIsForgottenWithItsDraft() {
        let documents = SearchResult(name: "Documents", path: "/Users/me/Documents", isFolder: true)
        let report = SearchResult(name: "report.pdf", path: "/Users/me/Documents/report.pdf")
        let (c, _) = composer(key: .enter)
        _ = c.handleKeyDown(at)
        type("o", c)
        _ = c.handleKeyDown(tab)
        type("~/Doc", c)
        _ = c.receiveLive([documents], for: "~/Doc")
        _ = c.handleKeyDown(tab)
        #expect(c.currentLiveResults == [documents])
        _ = c.handleKeyDown(escKey)
        #expect(c.draft.isEmpty)
        _ = c.handleKeyDown(at)
        type("o", c)
        _ = c.handleKeyDown(tab)
        type("/Users/me/Documents/", c)
        _ = c.receiveLive([report], for: "/Users/me/Documents/")
        #expect(c.currentLiveResults == [report], "no folder row left from the draft before: \(c.currentLiveResults.map(\.name))")
    }

    @Test func onlyContentMatchesAsYouTypeAreListedToPickFrom() {
        let notes = SearchResult(name: "notes.md", path: "/Users/me/notes.md", matchedContent: true)
        let todo = SearchResult(name: "todo.txt", path: "/Users/me/todo.txt", matchedContent: true)
        let (c, _) = composer(key: .enter)
        _ = c.handleKeyDown(at)
        type("o", c)
        _ = c.handleKeyDown(tab)
        type("xyz", c)
        _ = c.receiveLive([notes, todo], for: "xyz")
        #expect(!c.opensLiveResult)
        // Nothing is named like the text: ⏎ doesn't open the first, it searches and lists them to pick from.
        let listed = c.handleKeyDown(enterKey)
        #expect(listed.effects.first == .search(query: "xyz", id: 1) && !listed.effects.contains(.open(path: notes.path)))
        #expect(c.isLevelTwo && c.receiveSearch([notes, todo], id: 1) == [.showPanel] && c.choices.map(\.label) == ["1", "2"])
        // Back to the text: one picked with ↓ opens right away.
        _ = c.handleKeyDown(escKey)
        _ = c.receiveLive([notes, todo], for: "xyz")
        _ = c.handleKeyDown(downKey)
        #expect(c.opensLiveResult && c.handleKeyDown(enterKey).effects.last == .open(path: todo.path))
        // A name match first: ⏎ opens it, as before.
        let (d, _) = composer(key: .enter)
        _ = d.handleKeyDown(at)
        type("o", d)
        _ = d.handleKeyDown(tab)
        type("notes", d)
        let named = SearchResult(name: "notes", path: "/Users/me/notes", isFolder: true)
        _ = d.receiveLive([named, notes], for: "notes")
        #expect(d.opensLiveResult && d.handleKeyDown(enterKey).effects.last == .open(path: named.path))
    }

    @Test func aContentMatchMovedToWithTheArrowsOpensTheFirstToo() {
        let notes = SearchResult(name: "notes.md", path: "/Users/me/notes.md", matchedContent: true)
        let todo = SearchResult(name: "todo.txt", path: "/Users/me/todo.txt", matchedContent: true)
        func contentMatches() -> Composer {
            let (c, _) = composer(key: .enter)
            _ = c.handleKeyDown(at)
            type("o", c)
            _ = c.handleKeyDown(tab)
            type("xyz", c)
            _ = c.receiveLive([notes, todo], for: "xyz")
            return c
        }
        // ↓ then ↑: back on the first, picked with the arrows: ⏎ opens it (it listed them, and the footer said so).
        let c = contentMatches()
        _ = c.handleKeyDown(downKey)
        _ = c.handleKeyDown(upKey)
        #expect(c.liveHighlight == 0 && c.opensLiveResult)
        #expect(c.handleKeyDown(enterKey).effects.last == .open(path: notes.path))
        // Round from the last to the first, and from the first to the last.
        let d = contentMatches()
        _ = d.handleKeyDown(downKey)
        _ = d.handleKeyDown(downKey)
        #expect(d.liveHighlight == 0 && d.opensLiveResult)
        let e = contentMatches()
        _ = e.handleKeyDown(upKey)
        #expect(e.liveHighlight == 1 && e.opensLiveResult && e.handleKeyDown(enterKey).effects.last == .open(path: todo.path))
        // New results: the highlight stays on the result moved to while that is listed, else it starts again at the
        // first, not picked. A change to the text: at the first too.
        let f = contentMatches()
        _ = f.handleKeyDown(downKey)
        _ = f.receiveLive([todo, notes], for: "xyz")
        #expect(f.liveHighlight == 0 && f.currentLiveResults.first == todo && f.opensLiveResult)
        _ = f.receiveLive([notes], for: "xyz")
        #expect(f.liveHighlight == 0 && !f.opensLiveResult)
        _ = f.receiveLive([notes, todo], for: "xyz")
        _ = f.handleKeyDown(downKey)
        type("a", f)
        _ = f.handleKeyDown(backspaceKey)  // the same text again: its results show, as they were before the "a"
        #expect(f.draft == "@open xyz" && f.currentLiveResults == [notes, todo])
        #expect(f.liveHighlight == 0 && !f.opensLiveResult)
        #expect(f.handleKeyDown(enterKey).effects.first == .search(query: "xyz", id: 1))
    }

    @Test func commandCopiesTheHighlightedResult() {
        let (c, _) = translating()
        _ = c.receive(final, isFinal: true, id: 1)
        let copy = c.handleKeyDown(KeyEvent(keyCode: 0x08, characters: "c", modifiers: .command))
        #expect(copy == .consumed([.copy("Hi there."), .notice("已复制")]) && c.phase == .choosing)
        _ = c.handleKeyDown(downKey)
        #expect(c.handleKeyDown(KeyEvent(keyCode: 0x08, characters: "c", modifiers: .command)).effects.first == .copy("Hello."))
        // With nothing to copy, ⌘C is the app's.
        let (d, _) = composer()
        #expect(d.handleKeyDown(KeyEvent(keyCode: 0x08, characters: "c", modifiers: .command)) == .passThrough)
    }
}

extension ComposerTests {
    /// A held key goes no further than its first press: holding ⏎ runs the command, and the repeats don't
    /// insert the result (or send a message shown to confirm).
    @Test func heldKeysDontConfirm() {
        let held = KeyEvent(keyCode: VirtualKey.returnKey, characters: "\r", isRepeat: true)
        let (c, _) = improveDraft(key: .enter)
        type("nihao", c)
        #expect(c.handleKeyDown(enterKey).effects.first == .startConversion(input: "你好", id: 1))
        #expect(c.handleKeyDown(held) == .consumed())
        _ = c.receive(final, isFinal: true, id: 1)
        #expect(c.handleKeyDown(held) == .consumed() && c.isLevelTwo)
        #expect(c.handleKeyDown(KeyEvent(keyCode: 0x12, characters: "1", isRepeat: true)) == .consumed() && c.isLevelTwo)
        #expect(!commits(c.handleKeyDown(enterKey)).isEmpty)  // pressed again: inserted
        // Other held keys still repeat (⌫ in a draft).
        let (d, _) = improveDraft(key: .enter)
        type("nihao", d)
        _ = d.handleKeyDown(spaceKey)
        let before = d.draft
        _ = d.handleKeyDown(KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}", isRepeat: true))
        #expect(d.draft != before)
    }
}
