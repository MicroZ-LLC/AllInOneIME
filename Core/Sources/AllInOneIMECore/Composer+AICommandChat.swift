import Foundation

// MARK: - An AI command's conversation

/// Every AI command (`Command.isAICommand`: `@improve`, `@translate`, a prompt command or plugin) runs in the conversation
/// of `@question` (owner, 0.7.8), with its keys: digits pick, ⇧⏎ inserts, Esc closes and leaves nothing, what is typed on
/// the line then ⏎ is the next round's instruction (⏎ with nothing typed inserts, as ⇧⏎: `aiChatEmptyReturn`), with no
/// round limit, the earlier rounds kept as history. Round 1 is
/// the command on the text (or the selection), as fast as before (`Converter`'s fast route); its rows are its versions
/// 1…n, then `0` the original, there from the start and when the request fails, so the text typed is never lost
/// (`aiChatMemo`). A later round's rows are its versions (no `0`).
extension Composer {
    /// The conversation shown is an AI command's (`isQuestionChat`, not `@question`'s).
    public var isAIChat: Bool { isQuestionChat && activeCommand != .question }

    /// An AI command's rounds and picks (`chatWorkedOut`): each answer read by `AICommand.round` (its block of versions,
    /// shown while it streams in; an answer without one is one version), a version that only repeats the original or
    /// another of its round's hidden, then in round 1 the original as `0`. The latest round's versions are numbered 1…n
    /// and the original 0, none while it comes in (a digit typed then starts the next instruction, as in `@question`).
    /// What ⇧⏎ inserts with nothing highlighted: the latest round's version 1 once it is all in, else in round 1 the
    /// original. Each version shown keeps its place in the answer (`ChatMemo.places`).
    func aiChatMemo(_ source: ChatMemo.Source, _ written: [QuestionChat.Round], original: String, complete: Bool) -> ChatMemo {
        var rounds: [QuestionChat.Round] = [], picks: [Choice] = [], latestStart = 0, places: [[Int]] = []
        for (index, round) in written.enumerated() {
            let latest = index == written.count - 1, done = complete || !latest
            var parsed = AICommand.round(question: round.question, written: round.answer, complete: done)
            var seen: Set<String> = index == 0 ? [original.wordingKey] : []
            let shown = parsed.versions.enumerated().filter { place, version in
                // The last one still coming in may yet differ.
                let incoming = !done && place == parsed.versions.count - 1
                return incoming || seen.insert(AICommand.labelled(version).text.wordingKey).inserted
            }
            parsed.versions = shown.map(\.element)
            places.append(shown.map(\.offset))
            if latest { latestStart = picks.count }
            for (place, version) in parsed.versions.enumerated() {
                let finished = done || place < parsed.versions.count - 1
                picks.append(Choice(label: latest && !source.answering ? String(place + 1) : "", kind: .version,
                                    text: AICommand.labelled(version).text, isComplete: finished))
            }
            rounds.append(parsed)
        }
        let latestVersion = picks.indices.dropFirst(latestStart).first { Self.picks(picks[$0]) }
        var defaultPick = latestVersion ?? latestStart
        if refinements.isEmpty {
            picks.append(Choice(label: source.answering ? "" : "0", kind: .original, text: original, isComplete: true))
            if latestVersion == nil { defaultPick = picks.count - 1 }
        }
        return ChatMemo(source: source, rounds: rounds, picks: picks, latestStart: latestStart, defaultPick: defaultPick,
                        places: places)
    }

    /// What the results of `start` (`startAction`) can be refined from: the AI's answers (not a program's output, nor a
    /// text with commands inside it, whose outputs the model saw but the composer doesn't have). An AI command's are a
    /// conversation (`isAIChat`), with commands inside its text too: its later rounds have the text as typed.
    func refinable(_ start: Effect, command: Command, input: String) -> Refinement.Request? {
        switch start {
        case .startPlan where command.isAICommand:
            return command.preset != nil ? .writing(command, input: input) : .command(command, input: input)
        case let .startConversion(input, _): return .writing(command, input: input)
        case let .startCommand(command, input, _) where command.kind == .generate: return .command(command, input: input)
        default: return nil
        }
    }

    /// Round 1 of an AI command failed (`fail`, or an empty answer: `receive`): the conversation stays up with what went
    /// wrong (`refineError`) and the original to insert (`0`, ⇧⏎); ⏎ asks again (`retryAICommand`). What was typed on the
    /// line meanwhile goes, as when `@question`'s first answer fails (`failing`): there is no answer for it, and ⏎ asking
    /// again would drop it unseen (review of 0.7.8). Nil: not that.
    func aiFirstRoundFailed(_ message: String) -> [Effect]? {
        guard activeCommand?.isAICommand == true, refineRequest != nil, refinements.isEmpty, chatIsAnswering else { return nil }
        dropNextQuestion()
        result = .empty
        refineError = message
        highlightOverride = nil
        phase = .choosing
        return [.showPanel]
    }

    /// The rows of `@improve`/`@translate` outside a conversation: `@edit` on a selection with an instruction typed before
    /// the command (spec rule 16: unchanged in 0.7.8), or a failure: "0" the text as typed, then the rewrite, if any (one
    /// that only re-punctuates the original adds nothing).
    var editChoices: [Choice] {
        let original = originalText
        var out = [Choice(label: "0", kind: .original, text: original, isComplete: true)]
        var shownWordings: Set<String> = [original.wordingKey]
        for line in result.versions {
            if line.isComplete, !shownWordings.insert(line.text.wordingKey).inserted { continue }
            out.append(Choice(label: String(out.count), kind: .version, text: line.text, isComplete: line.isComplete))
        }
        return out
    }

    /// ⏎ after round 1 failed (`aiFirstRoundFailed`): it is asked again, as the action key did (a later round's failure
    /// keeps its instruction on the line instead: `refineFailed`). Nil: not that.
    func retryAICommand() -> [Effect]? {
        guard aiFirstRoundFailedShown else { return nil }
        return startAction().effects
    }

    /// Round 1 failed and the conversation shows only the original (`aiFirstRoundFailed`).
    private var aiFirstRoundFailedShown: Bool {
        isAIChat && phase == .choosing && refinements.isEmpty && result.versions.isEmpty
    }

    /// ⏎ with nothing on the continue line (no text, no pinyin, nothing attached) once the answer is in: it inserts what
    /// ⇧⏎ does (`chatInsertChoice`: the row highlighted, else version 1, else in round 1 the original). Owner, 0.7.8: a ⏎
    /// the panel takes never reaches the app, and one that did nothing would: in a Chromium page with a selection and no
    /// Accessibility nothing can be marked during it (it would replace the selection), so the page acts on it (Slack sends
    /// the message); an insert is never seen as a bare ⏎. Nil: not that (something typed or attached is the next round;
    /// after round 1 failed ⏎ asks again, `retryAICommand`; while the answer comes in ⏎ waits, as in `@question`).
    func aiChatEmptyReturn() -> [Effect]? {
        guard isAIChat, phase == .choosing, !aiFirstRoundFailedShown, replyState.followUp == nil,
              refineText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !(engine?.snapshot().isComposing ?? false) else { return nil }
        return commitChatPick(chatInsertChoice)
    }
}
