import Foundation

// MARK: - Recent questions

extension Composer {
    /// The text after "@question" while it's written (nil otherwise, or with the setting off): what the recent questions
    /// are listed for. Not on selected text: a question there is about it.
    public var questionQuery: String? {
        guard remembersQuestions, !isLevelTwo, voice == .off, !engineState.isComposing, selection == nil,
              draftCommand == .question else { return nil }
        return sentText
    }

    /// The recent questions with the text typed in them (`QuestionHistory.matching`), newest first: all of them with
    /// nothing typed. None: ⏎ asks as usual.
    public var questionMatches: [QuestionHistory.Entry] {
        guard let query = questionQuery, !questionHistory.entries.isEmpty else { return [] }
        return questionHistory.matching(query)
    }

    /// The recent question highlighted with ↑↓ (nil: none yet, and ⏎ asks the text typed).
    public var questionHighlight: Int? {
        guard let pick = questionPick, pick.draft == draft, pick.index < questionMatches.count else { return nil }
        return pick.index
    }

    /// Nothing is typed after "@question": the digits 1–5 pick from the list (with text, they're part of the question).
    public var questionDigitsPick: Bool { commandAtStart(of: draft)?.content == draft.endIndex && !questionMatches.isEmpty }

    /// Level two shows a saved answer (picked from the recent questions), not one just asked for; ⌘R asks again.
    public var showsSavedAnswer: Bool { phase == .choosing && recalled != nil }

    /// When the saved answer shown was given.
    public var savedAnswerDate: Date? { showsSavedAnswer ? recalled?.entry.date : nil }

    /// Keys while the recent questions are listed: ↑↓ highlight one (from none), a digit with nothing typed shows one's
    /// answer, so does Space as the action key on one highlighted. With Ask AI's rows above them (Composer+AskRows.swift),
    /// ↑↓ go over both, from the first, and Tab does the highlighted row as the action key does (Return and Tab alike in
    /// every list). Nil: the key acts as usual.
    func handleQuestionKey(_ event: KeyEvent) -> Response? {
        let plain = event.modifiers.subtracting(.capsLock).isEmpty
        if event.key == .arrow(.up) || event.key == .arrow(.down), plain,
           let moved = moveQuestionRows(up: event.key == .arrow(.up)) { return .consumed(moved) }
        if event.key == .tab, plain, !questionAskRows.isEmpty { return .consumed(actionKeyPressed() ?? []) }
        let found = questionMatches
        guard !found.isEmpty, event.modifiers.subtracting(.capsLock).isEmpty else { return nil }
        switch event.key {
        case .arrow(.up), .arrow(.down):
            let up = event.key == .arrow(.up)
            let next = questionHighlight.map { ($0 + (up ? -1 : 1) + found.count) % found.count } ?? (up ? found.count - 1 : 0)
            questionPick = (next, draft)
            return .consumed([.showPanel])
        case .space where actionKey == .space:
            guard let index = questionHighlight else { return nil }
            return .consumed(showSavedAnswer(at: index))
        default:
            break
        }
        if questionDigitsPick, let text = event.printableText, text.count == 1, let c = text.first, c.isASCII,
           let n = c.wholeNumberValue, n >= 1, found.indices.contains(n - 1) {
            return .consumed(showSavedAnswer(at: n - 1))
        }
        return nil
    }

    /// Shows the answer kept for a recent question in level two, as if it had just arrived: nothing is asked. Row 0 is
    /// the question; Esc goes back to the list.
    func showSavedAnswer(at index: Int) -> [Effect] {
        let found = questionMatches
        guard found.indices.contains(index), let command = draftCommand else { return [] }
        let entry = found[index]
        recalled = (entry, draft)
        questionPick = (index, draft)  // highlighted again when Esc comes back to the list
        cursorTail = ""
        draft = "\(commandTrigger)\(command.name) " + entry.question
        result = ConversionResult(versions: [CandidateLine(entry.answer, isComplete: true)])
        // Its rounds, to go on with (`QuestionChat`).
        loadThread(entry, command: command)
        searchResults = []
        pendingReminder = nil
        highlightOverride = nil
        activeCommand = command
        phase = .choosing
        return [.updateMarkedText, .showPanel]
    }

    /// ⌘R on a saved answer: its question is asked again, past any answer kept (`Effect.reask`), and the new answer
    /// takes the old one's place in the list (a saved conversation's: `reaskSaved`). Its conversation reaches no web
    /// address, and has no web search (`startAction(saved:)`), as a saved conversation's (`loadThread`).
    func reaskQuestion() -> [Effect] {
        guard recalled != nil else { return [] }
        // In an app with no AI the saved answers may still be shown (nothing is sent), but not asked again: the answer
        // stays up, with the notice.
        if let refusal = aiRefusal() { return [.notice(refusal), .showPanel] }
        recalled = nil
        questionPick = nil
        result = .empty
        activeCommand = nil
        // Read from a file, not typed now: a command in it that runs code stays text, and no address in it is reached.
        draftHasOutsideText = true
        setLevelOnePhase()
        return startAction(saved: true).effects.map {
            if case let .startCommand(command, input, id) = $0, command == .question { return .reask(command, input: input, id: id) }
            return $0
        }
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
        let entry = QuestionHistory.Entry(rounds: QuestionChat.rounds(first: question, turns: refinements, latest: answer.text), date: now())
        questionHistory.record(entry)
        return [.rememberQuestion(entry)]
    }
}
