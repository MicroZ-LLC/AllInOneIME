import Foundation

extension PanelPresenter {
    /// An @question conversation's rounds as the panel's rows (`chatModel`), oldest first: each a 问/答 (Q/A) pair, the
    /// earlier ones dimmed and shortened to a line, the latest answer in full. Where a round offered versions to insert
    /// (`QuestionChat.Drafts`) they follow its answer, a row each (the latest round's in full, numbered): they are what is
    /// picked, the answer above them only says what was done. `rowOf`: the row of each of `choices`
    /// (`Composer.chatChoices`, `QuestionChat.picks`: one per version, or per answer without any), by its index.
    func chatRows(_ rounds: [QuestionChat.Round], choices: [Composer.Choice]) -> (rows: [PanelModel.Row], rowOf: [Int: Int]) {
        func line(_ text: String) -> String { text.split(whereSeparator: \.isNewline).joined(separator: " ↵ ") }
        func shown(_ text: String, latest: Bool) -> String {
            latest ? SessionText.preview(text, limit: Self.latestLimit) : SessionText.preview(line(text), limit: Self.earlierLimit)
        }
        var rows: [PanelModel.Row] = [], rowOf: [Int: Int] = [:]
        var index = 0
        // A row picking the next of `choices`.
        func add(_ text: String, latest: Bool) {
            let choice = choices.indices.contains(index) ? choices[index] : nil
            rowOf[index] = rows.count
            rows.append(PanelModel.Row(label: choice?.label ?? "", text: text, kind: latest ? .translation : .original,
                                       isComplete: choice?.isComplete ?? true, pickable: choice.map(Composer.picks) ?? false,
                                       choice: index))
            index += 1
        }
        for (place, round) in rounds.enumerated() {
            let latest = place == rounds.count - 1
            rows.append(PanelModel.Row(label: "", text: t.tr("问：", "Q: ") + SessionText.preview(line(round.question), limit: Self.earlierLimit),
                                       kind: .original, pickable: false, choice: nil))
            let answer = t.tr("答：", "A: ") + shown(round.answer, latest: latest)
            guard !round.versions.isEmpty else {
                add(answer, latest: latest)
                continue
            }
            if !round.answer.isEmpty {
                rows.append(PanelModel.Row(label: "", text: answer, kind: latest ? .translation : .original, pickable: false, choice: nil))
            }
            round.versions.forEach { add(shown($0, latest: latest), latest: latest) }
        }
        return (rows, rowOf)
    }

    /// The digits that pick, as the footer says them ("1–3"): the versions the latest answer offered, else the answers,
    /// up to the round limit (none with a question session), 9 at most (no digit after it).
    func chatPickDigits(_ composer: Composer, latest: QuestionChat.Round?) -> String {
        let versions = latest?.versions.count ?? 0
        let last = versions > 0 ? min(versions, 9) : composer.questionSession ? 9 : min(QuestionChat.rounds(composer.questionRounds), 9)
        return last == 1 ? "1" : "1–\(last)"
    }
}
