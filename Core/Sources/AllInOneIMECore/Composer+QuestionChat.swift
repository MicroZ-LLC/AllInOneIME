import Foundation

// MARK: - An @question conversation

/// `@question` answered, what is typed is the next question, not a refine: the panel grows into a conversation of as many
/// rounds as the user wants, with every AI (`QuestionChat`; owner, 0.7.8: no round limit). The rounds are kept in the
/// refine plumbing: `refineRequest` is the first question, each of `refinements` an answer and the question typed after
/// it, `result` the latest answer. ⏎ (and the action key) asks the question typed, and with nothing typed does nothing
/// (`continueChat`); the versions the latest answer offered to insert, or every round's answer, are picked by their digit
/// (`chatChoices`), and those and the earlier rounds' with ↑↓ then ⇧⏎, or a click (`chatPicks`). Nothing is highlighted
/// once an answer is in: the next question's line is (`chatHighlight`, owner 0.7.8), and ⇧⏎ there inserts the latest
/// version 1 or answer, dropping a question half typed (`chatInsertChoice`). With ⌘⏎ at any round the panel offers to go
/// on in the coding agents installed (the one `@agent` hands to first), Claude, ChatGPT or Gemini, or to copy the
/// conversation (`handoffChoices`, ⌥1–⌥9; `ChatHandoff`).
extension Composer {
    /// What a hand-off says near the caret, in the interface language.
    public struct ChatMessages: Equatable, Sendable {
        /// Opened on the web without the conversation in the address (too long, or Gemini): it's on the clipboard.
        public var pasteIt: String
        public var copiedConversation: String
        /// Secure input is on: nothing is handed over (copying still works).
        public var secureInput: String
        /// The input method's session opened in Terminal, by its agent (`opened(_:)`).
        public var openedSessions: [SessionAgent: String]

        /// The input method's session on `agent` opened in Terminal.
        public func opened(_ agent: SessionAgent) -> String { openedSessions[agent] ?? "" }

        /// What a hand-off says in the interface language `language` (`InterfaceLanguage`).
        public static func make(language: String) -> ChatMessages {
            let t = InterfaceWords(language: language)
            return ChatMessages(
                pasteIt: t.tr("对话已复制到剪贴板：粘贴进去接着聊", "The conversation is on the clipboard: paste it"),
                copiedConversation: t.tr("已复制对话", "Copied the conversation"),
                secureInput: t.tr("系统安全输入已开启（密码框或锁屏），对话没有发出去",
                                  "Secure input is on (a password field or the lock screen): the conversation wasn't sent"),
                openedSessions: Dictionary(uniqueKeysWithValues: SessionAgent.allCases.map { agent in
                    (agent, t.tr("已在终端打开输入法的 \(agent.shortName) 会话", "Opened the input method's \(agent.shortName) session in Terminal"))
                }))
        }

        /// Made each time, as `ReplyMessages`' are.
        public static var chinese: ChatMessages { make(language: "zh-Hans") }
        public static var english: ChatMessages { make(language: "en") }
    }

    /// The results shown are a conversation, up and answering or answered: an @question (asked, or a saved one picked), or
    /// an AI command's (owner, 0.7.8: `Command.isAICommand`, `isAIChat`).
    public var isQuestionChat: Bool {
        guard let command = activeCommand, let request = refineRequest else { return false }
        switch request {
        case let .command(asked, _): guard asked == command, command == .question || command.isAICommand else { return false }
        case .writing: guard command.preset != nil else { return false }
        }
        switch phase {
        case .choosing, .translating: return true
        case .idle, .drafting, .failed: return false
        }
    }

    /// An @question conversation's answer is coming in, the first one too: the next question can be typed meanwhile
    /// (`typesRefine`), and the answer goes on.
    var chatIsAnswering: Bool {
        guard isQuestionChat, case .translating = phase else { return false }
        return true
    }

    /// Whether keys go into the refine line: while results can be refined, a refine runs or an @question answer comes in,
    /// the first too (what is typed is the next step, run with ⏎ once its results are in; the running one goes on).
    public var typesRefine: Bool { canRefine || isRefining || chatIsAnswering }

    /// The failure of the request running (not a refine's: `refineFailed`). An @question's first answer failing takes the
    /// next question typed meanwhile with it, its pinyin too: there is no answer to follow up, and the failure shows as before.
    func failing(_ message: String) -> Phase {
        if chatIsAnswering { dropNextQuestion() }
        return .failed(message)
    }

    /// The next question typed while the first answer came in, its pinyin too: gone with that answer's failure (`failing`,
    /// an AI command's `aiFirstRoundFailed`).
    func dropNextQuestion() {
        if let engine, engine.snapshot().isComposing {
            engine.clearComposition()
            engineState = engine.snapshot()
        }
        (refineText, replyState.linePasted) = ("", false)
    }

    /// Level two shows a saved answer (picked from the recent questions), not one just asked for; ⌘R asks again.
    public var showsSavedAnswer: Bool { phase == .choosing && recalled != nil }

    /// When the saved answer shown was given.
    public var savedAnswerDate: Date? { showsSavedAnswer ? recalled?.entry.date : nil }

    /// The conversation's rounds, oldest first, as the panel shows them: the first question as typed (the selection,
    /// when nothing was), the latest answer as far as it has come (empty while asked), each answer's versions read out
    /// (`QuestionChat.shown`). None outside one.
    public var chatRounds: [QuestionChat.Round] { chatWorkedOut()?.rounds ?? [] }

    /// An AI command's conversation: for each of `chatRounds`, each version's place among those its answer gave, before
    /// those repeating another were hidden (`aiChatMemo`): what it is, as a translation's language, goes by it. Empty
    /// outside one.
    public var chatVersionPlaces: [[Int]] { chatWorkedOut()?.places ?? [] }

    /// `chatRounds` and `chatPicks` as last worked out, and what from (`Source`): the panel and the keys ask for them
    /// several times for each key and each piece of an answer, and each time every round's versions were read out of
    /// its answer again (review of 0.7.8: a long conversation's typing lagged). Now once for each change of them.
    struct ChatMemo {
        /// What they are worked out from: an AI command's (`ai`) with its original too, so that another command's
        /// conversation on the same text never has them (review of 0.7.8).
        struct Source: Equatable {
            var first: String
            var turns: [Refinement.Turn]
            var latest: CandidateLine?
            var answering: Bool
            var ai: Bool
            var original: String
        }

        var source: Source
        var rounds: [QuestionChat.Round]
        var picks: [Choice]
        /// The first of `picks` of the latest round: those before it are the earlier rounds'.
        var latestStart: Int
        /// The pick ⇧⏎ inserts with nothing highlighted (`chatDefaultPick`).
        var defaultPick: Int
        /// An AI command's: each round's versions' places in its answer (`chatVersionPlaces`); none for `@question`.
        var places: [[Int]] = []
    }

    /// The rounds and picks now (`ChatMemo`): those kept while what they come from is the same, else worked out again.
    /// Nil outside a conversation.
    private func chatWorkedOut() -> ChatMemo? {
        guard isQuestionChat else { return nil }
        let typed = sentText, first = typed.isEmpty ? selection?.text ?? "" : typed
        let latest = result.versions.first, ai = isAIChat
        let source = ChatMemo.Source(first: first, turns: refinements, latest: latest, answering: chatIsAnswering, ai: ai,
                                     original: ai ? originalText : "")
        if let chatMemo, chatMemo.source == source { return chatMemo }
        let written = QuestionChat.rounds(first: first, turns: refinements, latest: latest?.text)
        if ai {
            let memo = aiChatMemo(source, written, original: source.original, complete: latest?.isComplete ?? true)
            chatMemo = memo
            return memo
        }
        let rounds = QuestionChat.shown(written, complete: latest?.isComplete ?? true)
        let latestComplete = latest?.isComplete ?? false
        let picks = QuestionChat.picks(rounds).map { pick in
            Choice(label: source.answering ? "" : pick.label, kind: pick.version == nil ? .answer : .version, text: pick.text,
                   isComplete: pick.round < rounds.count - 1 || latestComplete)
        }
        let start = max(picks.count - max(rounds.last?.versions.count ?? 0, 1), 0)
        let memo = ChatMemo(source: source, rounds: rounds, picks: picks, latestStart: start, defaultPick: start)
        chatMemo = memo
        return memo
    }

    /// The rounds as they were sent: the first question with the selection and the screenshot it was about, if any.
    var sentRounds: [QuestionChat.Round] {
        // An AI command's (`isAIChat`, a preset's request is `.writing`): as the panel shows them, the text it ran on first,
        // each version without its label line.
        if isAIChat {
            return chatRounds.map { QuestionChat.Round(question: $0.question, answer: $0.answer,
                                                       versions: $0.versions.map { AICommand.labelled($0).text }) }
        }
        guard case let .command(_, input)? = refineRequest else { return [] }
        let latest = result.versions.first
        return QuestionChat.shown(QuestionChat.rounds(first: input, turns: refinements, latest: latest?.text),
                                  complete: latest?.isComplete ?? true)
    }

    /// The round the latest answer is of (1 for the first question).
    public var chatRound: Int { refinements.count + 1 }

    /// Where the conversation can go on is shown: ⌘⏎ asked for it (the conversation itself has no last round).
    public var showsHandoff: Bool { isQuestionChat && phase == .choosing && handoffRequested }

    /// Every row of the conversation the highlight can rest on, oldest first, as the panel shows them
    /// (`QuestionChat.picks`): each round's versions, or its answer where it offered none (the latest round's can't be
    /// picked while it's coming in). Numbered (`label`): the latest round's versions where it offered some, else each
    /// round's first by its number (round 1's answer is 1, as before 0.7.8); the others are reached with ↑↓ and clicks.
    /// None is numbered while the latest answer comes in (review of 0.7.8): what the digits will pick isn't known yet (its
    /// versions, or every round's answer), and a digit typed then starts the next question (`handleRefineKey`).
    var chatPicks: [Choice] { chatWorkedOut()?.picks ?? [] }

    /// What digits pick (`choices`): the numbered ones of `chatPicks`, the latest round's versions 1…n where it offered
    /// some, else every round's answer (`QuestionChat.picks`).
    var chatChoices: [Choice]? {
        guard isQuestionChat else { return nil }
        return chatPicks.filter { !$0.label.isEmpty }
    }

    /// The pick ⇧⏎ inserts with nothing highlighted (the next question's line selected, `chatHighlight` nil), and the
    /// one ↑ or ↓ moves onto first, by its index in `chatPicks`: the latest round's version 1, else its answer (an AI
    /// command's round 1: the original, `0`, until a version is in: `aiChatMemo`).
    func chatDefaultPick(_ picks: [Choice]) -> Int {
        chatWorkedOut()?.defaultPick ?? 0
    }

    /// The pick ⇧⏎ inserts now (`handleChatReturn`), by its index in `chatPicks`: the one highlighted (`chatHighlight`),
    /// else the latest round's version 1 or answer (`chatDefaultPick`); nil while that is still coming in, outside a
    /// conversation, or with nothing to insert. The panel marks its row (`PanelModel.Chat.inserts`).
    public var chatInsertChoice: Int? {
        guard isQuestionChat else { return nil }
        let picks = chatPicks, index = chatHighlight ?? chatDefaultPick(picks)
        guard picks.indices.contains(index), Self.picks(picks[index]) else { return nil }
        return index
    }

    /// The row highlighted in a conversation, by its index in `chatPicks`; nil: none, the next question's line is
    /// selected, as it is once an answer is in (owner, 0.7.8): typing goes to the line, ⏎ asks it. ↑ or ↓ moves onto the
    /// rows (`moveChatHighlight`); Esc, ⌫ or anything typed on the line goes back to it (`handleChatKey`, `typeIntoRefine`).
    public var chatHighlight: Int? {
        guard isQuestionChat, let index = highlightOverride else { return nil }
        return min(max(index, 0), max(chatPicks.count - 1, 0))
    }

    /// `highlighted` in a conversation: the place among `choices` (the numbered picks) of the row ⇧⏎ inserts; with an
    /// earlier round's highlighted, which no digit picks, the latest round's first.
    func chatHighlighted() -> Int {
        let picks = chatPicks, numbered = picks.indices.filter { !picks[$0].label.isEmpty }
        let fallback = numbered.firstIndex(of: chatDefaultPick(picks)) ?? 0
        return chatHighlight.flatMap { numbered.firstIndex(of: $0) } ?? fallback
    }

    /// ↑ (-1) or ↓ (1) in a conversation, among `chatPicks` in the panel's order (`moveHighlight`). From the next
    /// question's line either moves onto the latest round's first (version 1, else its answer: `chatDefaultPick`, what ⇧⏎
    /// inserts there); ↑ goes on into the earlier rounds' versions and answers, up to the oldest, and ↓ down to the latest
    /// round's last, then back to the line (spec point 3: the line is the default).
    func moveChatHighlight(by delta: Int) -> [Effect] {
        let picks = chatPicks
        guard !picks.isEmpty else { return [] }
        guard let index = chatHighlight else {
            highlightOverride = chatDefaultPick(picks)
            return [.showPanel]
        }
        highlightOverride = index + delta >= picks.count ? nil : max(index + delta, 0)
        return [.showPanel]
    }

    /// `change` made to what the picks come from (an answer coming in: `receive`), the row highlighted the same row after
    /// it, not the one now at its index (review of 0.7.8: round 1's original, `0`, comes after its versions, which come in
    /// before it). A row of the latest round all in is found by what it is and says, where no other row says the same;
    /// one still coming in keeps its index (what it says so far may be what another says: review of 0.7.8, the highlight
    /// on a version 2 that began as version 1 went to version 1).
    func keepingChatHighlight(_ change: () -> Void) {
        guard let index = chatHighlight, let before = chatWorkedOut() else { return change() }
        change()
        guard index >= before.latestStart, before.picks.indices.contains(index), before.picks[index].isComplete,
              let after = chatWorkedOut() else { return }
        let picked = before.picks[index]
        let same = after.picks.indices.dropFirst(after.latestStart).filter {
            after.picks[$0].kind == picked.kind && after.picks[$0].text == picked.text
        }
        if same.count == 1 { highlightOverride = same[0] }
    }

    /// Inserts pick `index` of `chatPicks` (⇧⏎, a click) as any answer picked is (`commitChoice`): typed out where results
    /// are. Nothing for nil, past them, or one still coming in.
    func commitChatPick(_ index: Int?) -> [Effect] {
        let picks = chatPicks
        guard let index, picks.indices.contains(index), Self.picks(picks[index]) else { return [] }
        // An AI command's original (`0`) on the selection: it stays as it is.
        if picks[index].kind == .original, selection != nil { return finish(committing: "", selection: .kept) }
        if typesResults { return finish(committing: "", selection: .replaced) + [.typeOut(picks[index].text)] }
        return finish(committing: picks[index].text)
    }

    /// An answer all in (`receive`): in a conversation the next question's line is selected, no row (`chatHighlight`;
    /// not the latest round's, which ↓ moved onto while it came in, either); a row of an earlier round ↑ moved onto
    /// meanwhile stays highlighted (review of 0.7.8: ⇧⏎ inserts what is marked). An `@question`'s answer is kept
    /// (`rememberAnswer`).
    func answerIn() -> [Effect] {
        // The picks of the rounds before the latest come first (`QuestionChat.picks`): a version each, or its answer.
        let earlier = chatWorkedOut()?.latestStart ?? 0
        if isQuestionChat, (highlightOverride ?? earlier) >= earlier { highlightOverride = nil }
        return rememberAnswer()
    }

    /// An `@question` answered (`receive`, final): kept with its question, newest first (`questionHistory`), unless the
    /// setting is off, secure input is on, it was asked on selected text or with something attached (a screenshot's text,
    /// someone else's, isn't kept, nor synced; asked again later, it wouldn't be there), or it's a saved answer shown again.
    func rememberAnswer() -> [Effect] {
        guard remembersQuestions, phase == .choosing, recalled == nil, activeCommand == .question, selection == nil,
              attachment == nil, !hasQuestionScreenshot, !secureInputActive(), let answer = result.versions.first, answer.isComplete,
              !answer.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        let question = sentText
        guard !question.isEmpty else { return [] }
        // A conversation is kept whole, by its first question.
        let rounds = QuestionChat.shown(QuestionChat.rounds(first: question, turns: refinements, latest: answer.text))
        let entry = QuestionHistory.Entry(rounds: rounds, date: now())
        questionHistory.record(entry)
        return [.rememberQuestion(entry)]
    }

    /// ⌘R on a saved answer asks it again, for a fresh answer: a single question as it was asked (`reaskQuestion`), a
    /// conversation's latest question with the rounds before it. What was typed goes; the fresh answer takes the saved
    /// one's place (`rememberAnswer`). Letters always start the next question.
    func reaskSaved() -> [Effect] {
        guard showsSavedAnswer, let entry = recalled?.entry else { return [] }
        guard entry.thread.count > 1, let last = refinements.last else { return reaskQuestion() }
        if let refusal = aiRefusal() { return [.notice(refusal), .showPanel] }
        // Pinyin being typed goes (`convertComposition` on nothing left only reads the engine's state again).
        if let engine, engine.snapshot().isComposing {
            engine.clearComposition()
            _ = convertComposition(engine)
        }
        refinements.removeLast()
        result = last.answer
        refineText = last.instruction
        handoffRequested = false
        return runRefine(fresh: true)
    }

    /// A saved question picked (`showSavedAnswer`): its rounds, to go on with; the latest answer is `result`. Its
    /// session conversation reaches no web address, and has no web search (`SessionWeb.only([])`): the saved rounds
    /// don't say what of their questions the user typed (a page's text, a command's output may be in one), so none of
    /// their addresses is taken for typed; one typed in a follow-up may be read (`runRefine`).
    func loadThread(_ entry: QuestionHistory.Entry, command: Command) {
        let (first, turns, latest) = QuestionChat.turns(entry.thread)
        refineRequest = .command(command, input: first)
        refinements = turns
        result = ConversionResult(versions: [CandidateLine(latest, isComplete: true)])
        (refineText, replyState.linePasted) = ("", false)
        refineError = nil
        handoffRequested = false
        questionConversation = QuestionConversation(web: .only([]))
        // The session's own conversation now may be another one: going on elsewhere takes the rounds as shown.
        providerAnswered = questionConversation?.id
    }

    /// Keys of an @question conversation before the refine line's (`handleRefineKey`). Esc with a row highlighted goes
    /// back to the next question's line (`chatHighlight`). Esc else, at any round: the panel
    /// closes and nothing goes into the field, whatever is typed on the line (pinyin too), and while an answer comes in;
    /// it never steps back a round, and the rounds answered stay in the recent questions (`rememberQuestion`), where the
    /// conversation goes on. A saved answer picked from them (`showsSavedAnswer`) isn't one yet: Esc goes back to the
    /// list at once, at any of its rounds (`backToDraft`). Space with nothing typed on the line does nothing: only ⇧⏎ inserts the answer (owner
    /// 2026-11-15). ⏎ and ⇧⏎: `handleChatReturn`. Nil: not a conversation, or another key.
    func handleChatKey(_ event: KeyEvent) -> Response? {
        guard isQuestionChat else { return nil }
        // ⌘V, ⌃V: the clipboard for the follow-up (a screenshot attached to it); ⏎ while it's read, ⌫ to take it away.
        if let response = followUpPasteKey(event) ?? followUpAttachmentKey(event) { return response }
        let modifiers = event.modifiers.subtracting(.capsLock)
        // A row highlighted: Esc goes back to the next question's line (`chatHighlight`), as typing on it does; so does
        // ⌫, deleting there what is typed, if anything (never a round back from a row).
        if event.key == .escape, chatHighlight != nil {
            highlightOverride = nil
            return .consumed([.showPanel])
        }
        if event.key == .backspace, modifiers.isEmpty, chatHighlight != nil {
            highlightOverride = nil
            let typing = !refineText.isEmpty || (engine?.snapshot().isComposing ?? false)
            return typing ? nil : .consumed([.showPanel])
        }
        // Esc with any modifier held closes as well (never the round back the line's Esc would take).
        if event.key == .escape {
            return .consumed(showsSavedAnswer ? backToDraft() : finish(committing: "", selection: .kept))
        }
        let plain = modifiers.isEmpty
        if !plain { return handleChatReturn(event) }
        // Space on an empty line (with something typed or pinyin, `handleRefineKey` has it).
        if event.key == .space, refineText.isEmpty, !(engine?.snapshot().isComposing ?? false) { return .consumed() }
        return handleChatReturn(event)
    }

    /// ⏎ and ⇧⏎ in an @question conversation: ⏎ goes on with it (`continueChat`), ⇧⏎ inserts the answer selected, a
    /// question half typed (its pinyin too) dropped. Nil: not a conversation, or another key.
    private func handleChatReturn(_ event: KeyEvent) -> Response? {
        guard isQuestionChat, event.key == .enter || event.key == .keypadEnter else { return nil }
        switch event.modifiers.subtracting(.capsLock) {
        case []: return .consumed(continueChat())
        case .shift: return .consumed(commitChatPick(chatInsertChoice))
        default: return nil
        }
    }

    /// ⏎ in the conversation, and the action key: it goes on. The question typed (its pinyin converted first) is asked
    /// as the next round (`runRefine`: with where it can go on shown, these stay and it waits for the hand-off); with
    /// nothing typed nothing is inserted and the panel stays (an AI command's inserts what ⇧⏎ does:
    /// `aiChatEmptyReturn`). While an answer comes in, the question typed meanwhile waits for it (only its pinyin is
    /// converted). Text selected in a message goes, whatever the action key (review of 0.7.8: an Option tap never passes
    /// `chatSelectionKey`, which takes it away for ⏎).
    func continueChat() -> [Effect] {
        chatTextSelection = nil
        if let effects = retryAICommand() ?? aiChatEmptyReturn() { return effects }
        return typesRefine ? runRefine() : []
    }

    /// ⌘⏎ shows where the conversation can go on (at any round, once an answer is in); while it's shown ⌥1, ⌥2 … pick
    /// one (`handleNumberedPick`). ⌘R on a saved answer asks it again (`reaskSaved`). Nil: the key acts as usual.
    func handleHandoffKey(_ event: KeyEvent) -> Response? {
        let modifiers = event.modifiers.subtracting(.capsLock), primary = Modifiers.kind(modifierRoles.primary)
        // ⌘R (⌘⇧R too) on a saved answer: asked again.
        if showsSavedAnswer, modifiers.contains(primary), modifiers.isSubset(of: [primary, .shift]),
           event.charactersIgnoringModifiers.lowercased() == "r" {
            return .consumed(reaskSaved())
        }
        let isReturn = event.key == .enter || event.key == .keypadEnter
        // ⌘⏎ never reaches the app while an @question panel is up (a chat app would send what's in its field): while
        // the answer comes in (or after a failure) it does nothing; once it's in, it shows the choices.
        let chatCommand = activeCommand == .question || activeCommand?.isAICommand == true
        if isReturn, modifiers == primary, isLevelTwo, chatCommand, !(isQuestionChat && phase == .choosing) {
            return .consumed()
        }
        guard isQuestionChat, phase == .choosing, modifiers == primary, isReturn else { return nil }
        handoffRequested = true
        return .consumed([.showPanel])
    }

    /// Where the conversation's button goes on (`PanelModel.Chat.continueButton`, owner 2026-12-15): the input method's
    /// session where the questions went to it and it gave every answer (⌘⏎'s first, `handoffShown`); else the provider's
    /// model's maker's CLI, app or web chat (`providerContinue`); else, a model of another maker's,
    /// `Config.questionContinueIn`'s first offered. Nil outside a conversation and while an answer comes in (⌘⏎ does
    /// nothing then either).
    public var continueTarget: ChatHandoff.Destination? {
        guard isQuestionChat, phase == .choosing else { return nil }
        return (questionSession && !providerAnsweredHere ? nil : providerContinue) ?? handoffShown.first
    }

    /// Whether an answer of the conversation in the panel came from the provider (`providerAnswered`): where the
    /// questions go to the input method's session, the provider answered in its place (the session unavailable, or
    /// failing before it answered), so the conversation isn't in the session (owner 2026-12-15: Kiro CLI resumed an empty
    /// chat).
    var providerAnsweredHere: Bool {
        providerAnswered != nil && providerAnswered == questionConversation?.id
    }

    /// Whether going on in the input method's session is offered (`handoffShown`, `handOff(to:)`): not for a question
    /// asked with the window in front (`askedWithFront`), nor once the provider answered in the session's place
    /// (`providerAnsweredHere`).
    var offersSession: Bool { !askedWithFront && !providerAnsweredHere }

    /// Goes on where the choice `digit` (one-based: ⌥1, ⌥2 …) of those shown is: what its ⌥digit does, and a click on it
    /// in the panel (`SessionEvent.handoff`). Nothing while they aren't shown, or past them. `0`: the conversation's
    /// button clicked, ⌘⏎'s first without the list (`continueTarget`); no key does that.
    public func handOff(digit: Int) -> [Effect] {
        if digit == 0 { return continueTarget.map { handOff(to: $0) } ?? [] }
        let choices = handoffShown
        guard showsHandoff, choices.indices.contains(digit - 1) else { return [] }
        return handOff(to: choices[digit - 1])
    }

    /// Where the conversation can go on, as ⌘⏎ shows them (`handoffChoices`). Asked with the window in front, never the
    /// input method's session, whose history holds the window's text (R10.11), nor once the provider answered in its place
    /// (`providerAnsweredHere`): in its place its agent started afresh with the conversation as shown, where it has a
    /// Terminal hand-off of its own (Claude Code, Kiro CLI).
    public var handoffShown: [ChatHandoff.Destination] {
        guard !offersSession, let place = handoffChoices.firstIndex(of: .claudeSession) else { return handoffChoices }
        var choices = handoffChoices
        if let own = questionSessionAgent.agentKind.map(ChatHandoff.Destination.init(agent:)), !choices.contains(own) {
            choices[place] = own
        } else {
            choices.remove(at: place)
        }
        return choices
    }

    /// Whether the conversation's first question went with the window in front (Ask AI with what's in front).
    var askedWithFront: Bool {
        if case .front? = attachment { return true }
        return false
    }

    /// Goes on with the conversation in `destination`: the selected text, the screenshot's text or the window in front's
    /// the first question was about (if any: the window's as that request had it, never read again; owner 2026-12-15,
    /// was R10.11's nothing of it), the rounds so far as they were shown, "Let's continue this discussion." and the next
    /// question typed, if any (`ChatHandoff`). The panel closes and nothing is inserted (a selection stays as it is). Only
    /// copying works during secure input or in an app with no AI. `.atAgent` is the agent `@agent` hands to
    /// (`pickedAgent`); with none installed, nothing happens.
    public func handOff(to destination: ChatHandoff.Destination) -> [Effect] {
        guard isQuestionChat, phase == .choosing, destination != .claudeSession || offersSession else { return [] }
        // Pinyin still being typed goes in the follow-up first.
        if let engine, engine.snapshot().isComposing { _ = convertComposition(engine) }
        if destination != .copy {
            if secureInputActive() { return [.notice(chatMessages.secureInput), .showPanel] }
            if let refusal = aiRefusal() { return [.notice(refusal), .showPanel] }
        }
        // An AI command's round 1 went the fast way, never to the session (`Converter`): its CLI starts in Terminal with the
        // whole conversation instead, as for `@agent`'s.
        // Kiro CLI's chat resumes its conversation without showing the rounds before (owner 2026-12-15: "an empty chat"):
        // it starts afresh with them too.
        if destination == .claudeSession, isAIChat || questionSessionAgent == .kiro, let agent = questionSessionAgent.agentKind {
            return handOff(to: ChatHandoff.Destination(agent: agent))
        }
        // The session has the rounds already: only the next question typed goes along.
        if destination == .claudeSession {
            let followUp = refineText.trimmingCharacters(in: .whitespacesAndNewlines)
            return finish(committing: "", selection: .kept) + [.continueClaudeSession(followUp: followUp),
                                                                 .notice(chatMessages.opened(questionSessionAgent))]
        }
        // A question about the selection, a screenshot or the window in front: their text as a block of its own, the
        // question as the panel shows it (not the prompt it was sent in: `Prompt.withScreenshot`, `withFrontContext`).
        var rounds = sentRounds
        let selected = selectionInUse.flatMap { sentText.isEmpty ? nil : $0 }
        // The screenshot attached, if the first question went with it (a saved one shown while it's attached didn't).
        let screenshot = askedWithFront ? nil : screenshotText(for: .question).flatMap { text in
            rounds.first?.question.hasSuffix(Prompt.withScreenshot("", text)) == true ? text : nil
        }
        if selected != nil || screenshot != nil || askedWithFront, let shown = chatRounds.first, !rounds.isEmpty {
            rounds[0].question = shown.question
        }
        let followUp = refineText
        var front: FrontContext?
        if case let .front(.ready(read))? = attachment { front = read }
        let limit = FrontContext.limit(provider)  // as much of it as went (`frontText`)
        func handoffPrompt(guide: String? = nil) -> String {
            ChatHandoff.prompt(rounds, followUp: followUp, selection: selected, screenshot: screenshot, front: front, limit: limit,
                               guide: guide)
        }
        guard let action = ChatHandoff.action(destination, prompt: handoffPrompt(),
                                              copied: ChatHandoff.copied(rounds, followUp: followUp, selection: selected,
                                                                         screenshot: screenshot, front: front, limit: limit),
                                              atAgent: pickedAgent) else { return [] }
        // A coding agent reads files: for a conversation about AllInOneIME it is told where the user guide is.
        func guided(_ sent: String) -> String {
            let asked = (rounds.map(\.question) + [followUp]).map(UserGuide.question(in:)).joined(separator: "\n")
            return userGuidePath.flatMap { UserGuide.isAbout(asked) ? handoffPrompt(guide: $0) : nil } ?? sent
        }
        let done = finish(committing: "", selection: .kept)
        switch action {
        case let .agent(agent, sent):
            let prompt = guided(sent)
            // Claude Code by its own effect (the one it always had); the others by theirs.
            let start: Effect = agent == .claude ? .continueInClaudeCode(prompt: prompt) : .continueInAgent(agent, prompt: prompt)
            return done + [start, .notice(messages.opened(agent))]
        case let .codex(sent):
            return done + [.continueInCodex(prompt: guided(sent)), .notice(messages.opened(named: SessionAgent.codex.displayName))]
        case let .open(url, clipboard?):
            return done + [.copy(clipboard), .openLink(url), .notice(chatMessages.pasteIt)]
        case let .open(url, nil):
            return done + [.openLink(url)]
        case let .copy(text):
            return done + [.copy(text), .notice(chatMessages.copiedConversation)]
        }
    }
}

extension Composer.Messages {
    /// The notice of a hand-off to `agent` (`openedAgent`).
    public func opened(_ agent: AgentKind) -> String { opened(named: agentNames[agent] ?? agent.displayName()) }

    /// The same, the CLI started by its `name` ("Codex").
    public func opened(named name: String) -> String { openedAgent.replacingOccurrences(of: "{agent}", with: name) }
}
