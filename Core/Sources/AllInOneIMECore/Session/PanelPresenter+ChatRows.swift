import Foundation

extension PanelPresenter {
    /// An @question conversation's rounds as the panel's rows (`chatModel`), oldest first: each a 问/答 (Q/A) pair, the
    /// earlier ones dimmed and shortened to a line, the latest answer in full. The versions the latest answer offered
    /// (`QuestionChat.Drafts`) follow it, a numbered row each: they are what digits pick, the answer above them only says
    /// what was done. `rowOf`: the row of each of `choices` (`Composer.chatChoices`), by its index.
    func chatRows(_ rounds: [QuestionChat.Round], choices: [Composer.Choice]) -> (rows: [PanelModel.Row], rowOf: [Int: Int]) {
        func line(_ text: String) -> String { text.split(whereSeparator: \.isNewline).joined(separator: " ↵ ") }
        func choice(_ index: Int) -> Composer.Choice? { choices.indices.contains(index) ? choices[index] : nil }
        var rows: [PanelModel.Row] = [], rowOf: [Int: Int] = [:]
        // A row picking choice `index`.
        func add(_ text: String, choice index: Int, latest: Bool, label: String) {
            let picked = choice(index)
            rowOf[index] = rows.count
            rows.append(PanelModel.Row(label: picked?.label ?? label, text: text, kind: latest ? .translation : .original,
                                       isComplete: picked?.isComplete ?? true, pickable: picked.map(Composer.picks) ?? false,
                                       choice: index))
        }
        let versions = rounds.last?.versions ?? []
        for (index, round) in rounds.enumerated() {
            let latest = index == rounds.count - 1
            rows.append(PanelModel.Row(label: "", text: t.tr("问：", "Q: ") + SessionText.preview(line(round.question), limit: Self.earlierLimit),
                                       kind: .original, pickable: false, choice: nil))
            let answer = t.tr("答：", "A: ") + (latest ? SessionText.preview(round.answer, limit: Self.latestLimit)
                : SessionText.preview(line(round.answer), limit: Self.earlierLimit))
            guard latest, !versions.isEmpty else {
                add(answer, choice: index, latest: latest, label: String(index + 1))
                continue
            }
            if !round.answer.isEmpty {
                rows.append(PanelModel.Row(label: "", text: answer, kind: .translation, pickable: false, choice: nil))
            }
            for (offset, version) in versions.enumerated() {
                add(SessionText.preview(version, limit: Self.latestLimit), choice: index + offset, latest: true, label: String(offset + 1))
            }
        }
        return (rows, rowOf)
    }

    /// The digits that pick, as the footer says them ("1–3"): the versions the latest answer offered, else the answers, up
    /// to the round limit (none with a question session), 9 at most (no digit after it).
    func chatPickDigits(_ composer: Composer, latest: QuestionChat.Round?) -> String {
        let versions = latest?.versions.count ?? 0
        let last = versions > 0 ? min(versions, 9) : composer.questionSession ? 9 : min(QuestionChat.rounds(composer.questionRounds), 9)
        return last == 1 ? "1" : "1–\(last)"
    }
}
