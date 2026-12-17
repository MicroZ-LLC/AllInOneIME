import Foundation

// `@question`'s rows (`Composer.questionAskRows`, `Composer.questionMatches`) and Ask AI's two rows' look, as
// `PanelPresenter.model(for:)` draws them.
extension PanelPresenter {
    /// "@question " and what is typed after it: Ask AI's two rows where the window in front may go with it
    /// (`Composer.questionAskRows`: what was typed, or with what's in front, the first highlighted), then the recent
    /// questions with the text in them, newest first (all of them with nothing typed), one picked showing its saved answer.
    /// With Ask AI's rows, each row its number (⌥ and it picks it, as in one @); the keys as the recent questions' are.
    func questionPanel(_ composer: Composer, into model: inout PanelModel) {
        let asks = composer.questionAskRows, found = composer.questionMatches
        let digits = composer.questionDigitsPick, key = t.name(composer.actionKey, terms: terms), paste = terms.paste
        let recent = found.enumerated().map { index, entry in
            PanelModel.Row(label: digits ? String(index + 1) : "",
                           text: SessionText.preview(entry.question.replacingOccurrences(of: "\n", with: " ")),
                           comment: t.ago(entry.date), kind: .candidate)
        }
        if asks.isEmpty {
            model.rows = recent
            model.highlighted = composer.questionHighlight
        } else {
            model.rows = numbered(asks.map { askRow($0, composer) } + recent)
            model.highlighted = composer.questionHighlight.map { asks.count + $0 } ?? composer.questionAskHighlighted
            model.hints = [PanelModel.Hint(pickByNumber, t.tr("选", "pick", key: "oneAt.pickByPlace"))]
        }
        // A question typed: Ask AI's rows say what the action key does ("do it ⏎"), so the line under them doesn't say it
        // again; with Space typing a space it says what the rows' keycap doesn't ("Space twice → …"), and stays.
        let repeatsRows = !asks.isEmpty && (composer.actionKey != .space || composer.spaceActs)
        model.status = composer.aheadSaysUnreadable ? .hint(FrontContext.cantRead(t, terms: terms))
            : composer.sentText.isEmpty
            ? .hint(t.tr("最近问过的：选一个看当时的答案，或者写新问题", "Recently asked: pick one to see its answer again, or write a new question"))
            : repeatsRows ? .none : .hint(SessionText.draftHint(composer, config: config.applying(app: app), language: language, terms: terms))
        // With Ask AI's rows (their ⌥+number keys): Esc said too, as the footer's text says it ("Esc 清除").
        defer { model.hints = model.withEscape(model.hints) }
        if found.isEmpty {
            // Ask AI's rows alone: the draft's keys, as before them.
            model.footer = t.tr("\(paste) 粘贴 · \(terms.backspace) 删字 · Esc 清除", "\(paste) paste · \(terms.backspace) delete · Esc clear")
            return
        }
        model.footer = composer.questionHighlight != nil
            ? t.tr("\(key) 看保存的答案 · ↑↓ 选择 · Esc 清除", "\(key) show the saved answer · ↑↓ choose · Esc clear")
            : digits ? t.tr("数字选择 · ↑↓ 选择 · \(paste) 粘贴 · Esc 清除", "Digits pick · ↑↓ choose · \(paste) paste · Esc clear")
            : t.tr("\(key) 提问 · ↑↓ 选择 · Esc 清除", "\(key) ask · ↑↓ choose · Esc clear")
    }

    /// Ask AI's row (`.write(.question)`) or Ask AI with what's in front's (`.askFront`), in one @'s list or `@question`'s.
    /// Beside the other, the plain one says only what was typed goes (its command's name after it, as every row of one @
    /// shows it); the other names what would go, as the chip did
    /// (`FrontContext.chip`, and Finder's files' text going too), or "Reading…" while the window is read, or not read yet
    /// in the draft (`Composer.aheadContext`). Nothing readable: dimmed in its place with why, nothing picks it (a click,
    /// a key on it only says why: `Composer.pickAhead`), and VoiceOver says it is dimmed (`PanelAccessibility`).
    func askRow(_ action: OneAt.Action, _ composer: Composer) -> PanelModel.Row {
        let doIt = t.tr("执行", "do it"), icon = IconToken.command(.question)
        guard action == .askFront else {
            let name = composer.commandTrigger + Command.question.name
            let comment = composer.offersAhead ? t.tr("只发送你打的字", "Only what you typed") + " · " + name : name
            return PanelModel.Row(label: "", text: t.tr("问 AI", "Ask AI"), comment: comment, kind: .candidate, icon: icon, action: doIt)
        }
        if composer.aheadUnreadable {
            return PanelModel.Row(label: "", text: t.tr("问 AI · 带上眼前的内容", "Ask AI · with what's in front"),
                                  comment: OneAt.Unavailable.frontUnreadable.reason(t), kind: .original, icon: icon,
                                  pickable: false, saysWhy: true)
        }
        let comment = composer.aheadContext.map { front in
            ([front.chip(t, limit: FrontContext.limit(composer.provider))] + (front.contentsNote(t).map { [$0] } ?? []))
                .joined(separator: " · ")
        } ?? FrontContext.reading(t)
        return PanelModel.Row(label: "", text: t.tr("问 AI · 带上眼前的内容", "Ask AI · with what's in front"), comment: comment,
                              kind: .candidate, icon: icon, action: doIt)
    }
}
