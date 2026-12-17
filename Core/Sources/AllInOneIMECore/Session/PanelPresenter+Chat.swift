import Foundation

// MARK: - An @question conversation

extension PanelPresenter {
    /// The panel of an `@question` conversation (`Composer.isQuestionChat`), drawn as a chat (owner, 0.7.8;
    /// `PanelModel.chat`): a light header with who answers and the round ("Claude · 第 2 轮"), where the conversation can go
    /// on on top after ⌘⏎, then the whole conversation, oldest first (`chatRows`), and the next question's line at the
    /// bottom, above the footer, "接着问…" while nothing is typed (an AI command's "接着说…"). The panel is sized to the
    /// current round, the earlier ones above it, out of view until scrolled to (`PanelModel.Chat`). While the next
    /// question's pinyin is composed, all of it stays, its candidates on a line of their own (`PanelModel.candidates`).
    func chatModel(for composer: Composer) -> PanelModel {
        var model = PanelModel()
        model.transcript = true
        let rounds = composer.chatRounds
        let picks = composer.chatPicks
        let answering: Bool
        if case .translating = composer.phase { answering = true } else { answering = false }
        let (rows, rowOf, current) = chatRows(rounds, picks: picks, ai: composer.isAIChat ? aiRows(composer) : nil)
        model.rows = rows
        // None while the next question's line is selected (`Composer.chatHighlight`).
        model.highlighted = composer.chatHighlight.flatMap { rowOf[$0] }
        // With text selected in a message ⇧⏎ inserts that: no row is marked (review of 0.7.8).
        let inserts = composer.chatSelected == nil ? composer.chatInsertChoice.flatMap { rowOf[$0] } : nil
        model.chat = PanelModel.Chat(title: chatTitle(composer), current: current,
                                     earlier: rounds.count > 1 ? "↑ " + roundName(rounds.count - 1) : nil,
                                     inserts: inserts, insertKey: terms.shiftEnter,
                                     // Not "Continue…", which the button's "Continue in …" says (owner, 0.7.8).
                                     placeholder: composer.isAIChat ? t.tr("接着说…", "Follow up…") : t.tr("接着问…", "Ask a follow-up…"),
                                     selection: composer.chatSelected.flatMap { Self.stillSelected($0, in: rows) },
                                     continueButton: composer.showsHandoff ? nil : composer.continueTarget.map { continueButton($0, composer) })
        // The values hidden from the AI, and an answer whose placeholder it changed past telling.
        if hidden > 0 {
            let original = rounds.first?.question ?? ""
            for (index, choice) in picks.enumerated() where choice.isComplete && Redaction.isAltered(choice.text, original: original) {
                if let row = rowOf[index] { model.rows[row].comment = PanelRedaction.changed(language: language) }
            }
        }
        // On top after ⌘⏎: where the conversation can go on. At the bottom: the next question, the caret after what is typed.
        if composer.showsHandoff {
            // Each its number, ⌥ and it picks it, said in the footer (owner, 0.7.5).
            model.handoff = PanelModel.Handoff(title: t.tr("在 Claude 或别的 AI 里接着聊", "Continue in Claude or another AI"),
                                               choices: numbered(composer.handoffShown.map {
                PanelModel.Handoff.Choice(shortcut: "", name: SessionText.shortName($0, picked: agent, custom: agentCommand,
                                                                      session: composer.questionSessionAgent, language: language))
            }))
            model.input = composer.refineLine.map { _ in Self.lineInput(composer) }
        } else if composer.typesRefine {
            model.input = Self.lineInput(composer)
        }
        model.header = [SessionText.selectionHeader(composer, language: language)].compactMap { $0 } + SessionText.followUpHeader(composer, language: language)
        if let error = composer.refineError { model.status = .error(error) }
        // One word for the waiting, in the status (where the answer comes) and, once that is gone, the footer's note.
        let waiting = composer.isAIChat ? aiLoading(composer) : t.tr("AI 回答中…", "Answering…")
        if answering, rounds.last?.answer.isEmpty ?? true, rounds.last?.versions.isEmpty ?? true || !composer.isAIChat {
            model.status = .loading(waiting)
        }
        chatFooter(composer, waiting: answering ? waiting : nil, into: &model)
        chatDetail(composer, answering: answering, into: &model)
        candidatesLine(composer, into: &model)
        return model
    }

    /// The next question's line (`Composer.refineLineShown`): its caret anywhere, its selection.
    static func lineInput(_ composer: Composer) -> PanelModel.Input {
        let shown = composer.refineLineShown
        return PanelModel.Input(text: shown.text, caret: shown.caret, selection: shown.selection)
    }

    /// `selected` while its row's message still reads, there, what was selected (an answer coming in may change it).
    static func stillSelected(_ selected: ChatTextSelection, in rows: [PanelModel.Row]) -> ChatTextSelection? {
        rows.indices.contains(selected.row) && rows[selected.row].copiedText(selected.range) == selected.text ? selected : nil
    }

    /// The conversation's button for `target` (`PanelModel.Chat.ContinueButton`): "↗ 在 Claude 中继续" by the session's
    /// short name, as the title says it, a coding agent's or the web's name (⌘⏎'s list's), a coding app's by what it
    /// opens (the Claude app's Claude Code, Codex); copying says so.
    func continueButton(_ target: ChatHandoff.Destination, _ composer: Composer) -> PanelModel.Chat.ContinueButton {
        let session = composer.questionSessionAgent
        let full = SessionText.shortName(target, picked: agent, custom: agentCommand, session: session, language: language)
        let app = [ChatHandoff.Destination.claudeApp: AgentKind.claude.displayName(), .codexApp: SessionAgent.codex.displayName][target]
        let name = target == .claudeSession ? session.shortName : app ?? target.agent?.displayName(custom: agentCommand) ?? full
        let said = target == .copy ? t.tr("复制对话", "Copy the conversation") : t.tr("在 \(name) 中继续", "Continue in \(name)")
        let all = terms.command(terms.enter)
        let hint = t.tr("\(full) · \(all) 看所有可以接着聊的地方", "\(full) · \(all) for every place to continue")
        return PanelModel.Chat.ContinueButton(label: target == .copy ? said : "↗ " + said, accessibilityLabel: said, hint: hint)
    }

    /// A round's name, as its start and the header say it: "第 2 轮", "Round 2" (`number` from 1, with no maximum).
    func roundName(_ number: Int) -> String { t.tr("第 \(number) 轮", "Round \(number)") }

    /// The header of a conversation: who answers it, the input method's session's CLI ("Claude", "Codex") or the model
    /// ("Claude Haiku 4.5", "AI"), and from round 2 the round of the latest answer. A saved answer reopened says so: who
    /// gave it isn't kept, and the session may not be where its button goes on (owner, 0.7.8: "Kiro" beside "Continue in
    /// Claude Code").
    func chatTitle(_ composer: Composer) -> String {
        if composer.isAIChat { return aiChatTitle(composer) }
        if composer.showsSavedAnswer { return withRound(t.tr("保存的回答", "Saved answer"), composer.chatRound) }
        // The CLI that answered, not the one set now: the settings may have changed while the conversation is open.
        let session = answer.map { $0.by.agent } ?? (composer.questionSession ? composer.questionSessionAgent : nil)
        return withRound(session?.shortName ?? modelName, composer.chatRound)
    }

    /// A header with its round after it, from round 2 ("Claude Haiku 4.5 · Round 2"); round 1 is the header alone.
    func withRound(_ header: String, _ round: Int) -> String { round > 1 ? header + " · " + roundName(round) : header }

    /// An @question conversation's rounds as the panel's rows (`chatModel`), oldest first, none of them folded: what the
    /// user asked ("你", "You"; under the round's name when there is more than one), the AI's answer ("AI"), and the
    /// versions it offered to insert (`QuestionChat.Drafts`), a row each: the latest round's in full and numbered, an
    /// earlier round's on one line, quieter (`PanelModel.Row.compact`). Everything of the earlier rounds is dimmed
    /// (`.original`). A round that offered versions picks those; one that didn't, its answer. What was said reads "问："
    /// and "答：" ("Q: ", "A: ") in the row's text, as before 0.7.8; the badges are drawn in their place (`Row.said`).
    /// `rowOf`: the row of each of `picks` (`Composer.chatPicks`, `QuestionChat.picks`: one per version, or per answer
    /// without any), by its index, which a click on the row picks; `current`: the first row of the latest round.
    /// An AI command's (`ai`: `aiRows`): each version without its label line, the label beside it, an earlier round that
    /// said nothing but its versions "给了 3 种说法", and in round 1 the original (`0`) after its versions.
    func chatRows(_ rounds: [QuestionChat.Round], picks: [Composer.Choice],
                  ai aiCommand: AIRows? = nil) -> (rows: [PanelModel.Row], rowOf: [Int: Int], current: Int) {
        func line(_ text: String) -> String { text.split(whereSeparator: \.isNewline).joined(separator: " ↵ ") }
        let you = t.tr("你", "You"), ai = "AI", asked = t.tr("问：", "Q: "), said = t.tr("答：", "A: ")
        var rows: [PanelModel.Row] = [], rowOf: [Int: Int] = [:], current = 0
        var index = 0
        // A row picking the next of `picks`.
        func add(_ row: PanelModel.Row) {
            var row = row
            let choice = picks.indices.contains(index) ? picks[index] : nil
            (row.label, row.isComplete, row.pickable, row.choice) = (choice?.label ?? "", choice?.isComplete ?? true,
                                                                     choice.map(Composer.picks) ?? false, index)
            rowOf[index] = rows.count
            rows.append(row)
            index += 1
        }
        for (place, round) in rounds.enumerated() {
            let latest = place == rounds.count - 1, kind: PanelModel.Row.Kind = latest ? .translation : .original
            if latest { current = rows.count }
            let name = rounds.count > 1 ? roundName(place + 1) : nil
            rows.append(PanelModel.Row(label: "", text: asked + SessionText.preview(round.question, limit: Self.latestLimit), kind: kind,
                                       pickable: false, chatLine: .question(badge: you, prefix: asked, round: name)))
            let answer = PanelModel.Row(label: "", text: said + SessionText.preview(round.answer, limit: Self.latestLimit), kind: kind,
                                        chatLine: .answer(badge: ai, prefix: said))
            // An AI command's round has only versions (an answer without a block is one), none while it is asked.
            guard !round.versions.isEmpty || aiCommand != nil else {
                add(answer)
                continue
            }
            if !round.answer.isEmpty || aiCommand != nil && !latest {
                var aiLine = answer
                if round.answer.isEmpty { aiLine.text = said + aiSaid(round.versions.count) }
                aiLine.pickable = false
                rows.append(aiLine)
            }
            for (number, version) in round.versions.enumerated() {
                let shown = aiCommand == nil ? version : AICommand.labelled(version).text
                add(PanelModel.Row(label: "", text: latest ? SessionText.preview(shown, limit: Self.latestLimit)
                                       : SessionText.preview(line(shown), limit: Self.earlierLimit),
                                   comment: aiCommand?.label(round: place, version: number, of: version) ?? "",
                                   kind: kind, chatLine: .version, compact: !latest))
            }
            if latest, let original = aiCommand?.original {
                add(PanelModel.Row(label: "", text: SessionText.preview(original, limit: Self.latestLimit), comment: t.tr("原文", "Original"),
                                   kind: kind, chatLine: .version))
            }
        }
        return (rows, rowOf, current)
    }

    /// The digits that pick, as the footer says them ("1–3"): the versions the latest answer offered, else the answers,
    /// a round's each, 9 at most (no digit after it).
    func chatPickDigits(_ rounds: [QuestionChat.Round]) -> String {
        let versions = rounds.last?.versions.count ?? 0
        let last = min(versions > 0 ? versions : max(rounds.count, 1), 9)
        return last == 1 ? "1" : "1–\(last)"
    }

    /// The footer of a conversation: what the keys do now (`chatFooters`).
    private func chatFooter(_ composer: Composer, waiting: String?, into model: inout PanelModel) {
        let copy = terms.copy, again = terms.again, enter = terms.enter, shiftEnter = terms.shiftEnter
        let pick = composer.isAIChat ? aiPickDigits(composer.chatPicks) : chatPickDigits(composer.chatRounds)
        let footers = chatFooters(savedAnswer: composer.showsSavedAnswer, pick: pick)
        if composer.refineIsComposing, !composer.showsHandoff {
            // The next question's pinyin: the conversation stays, its candidates on a line of their own (⏎ converts it and
            // asks, ⇧⏎ inserts the answer selected: `Composer.handleChatReturn`).
            followUpComposing(footer: footers.composing, into: &model)
        } else if let selected = chatSelectionFooter(composer) {
            model.footer = selected  // what the keys do with what is selected (0.7.8)
        } else if let waiting {
            model.footer = waiting + t.tr(" · 可以接着打下一个问题 · Esc 关闭", " · type the next question meanwhile · Esc close")
        } else if composer.showsHandoff {
            model.footer = pickByNumber + " " + t.tr("接着聊", "continue")
                + (composer.refineLine == nil ? "" : t.tr("，打的字一起带过去", ", with what you typed"))
                + footers.handoff
        } else if composer.showsSavedAnswer, composer.refineLine == nil {
            // A saved answer: ⌘R asks it again for a fresh one (a conversation's latest question). The digits said where
            // they pick more than its one answer: a conversation's, or a round's versions (review of 0.7.8).
            model.footer = composer.refinements.isEmpty && composer.chatRounds.last?.versions.isEmpty != false
                ? t.tr("\(enter) 追问 · \(shiftEnter) 上屏 · \(again) 重新问 · \(copy) 复制 · Esc 返回",
                       "\(enter) ask · \(shiftEnter) insert · \(again) re-ask · \(copy) copy · Esc back")
                : t.tr("\(enter) 追问 · \(shiftEnter) 上屏 · \(pick) 选 · \(again) 重新问 · \(copy) 复制 · Esc 返回",
                       "\(enter) ask · \(shiftEnter) insert · \(pick) pick · \(again) re-ask · \(copy) copy · Esc back")
        } else {
            // ⏎ asks the question typed (with nothing typed it does nothing), ⇧⏎ inserts the answer selected.
            model.footer = footers.idle
        }
    }

    /// On the footer's right: when it was saved, or how long the answer took; that earlier rounds were left out or
    /// shortened to fit the model; a new conversation and its tokens; the notice over them.
    private func chatDetail(_ composer: Composer, answering: Bool, into model: inout PanelModel) {
        var details: [String] = []
        if hidden > 0, !composer.showsSavedAnswer { details.append(PanelRedaction.hiddenLine(hidden, language: language)) }
        if shortened, !composer.showsSavedAnswer { details.append(t.tr("前面几轮已缩短", "earlier rounds shortened")) }
        if let note, !composer.showsSavedAnswer { details.append(note) }
        // What the answer was (a new conversation, its tokens); who gave it is the title's.
        if let answer, !composer.showsSavedAnswer {
            let said = answerDetail(answer)
            if !said.isEmpty { details.append(said) }
        }
        if !answering {
            if let date = composer.savedAnswerDate {
                details.append(t.tr("\(t.ago(date))保存", "saved \(t.ago(date))"))
            } else if let time {
                details.append(time)
            }
        }
        model.detail = details.isEmpty ? nil : details.joined(separator: " · ")
        if let notice { model.detail = notice }
    }
}
