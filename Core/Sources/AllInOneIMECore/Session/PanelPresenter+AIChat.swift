import Foundation

// MARK: - An AI command's conversation

extension PanelPresenter {
    /// What an AI command's conversation draws beyond `@question`'s (`chatRows`): its round 1's original (`0`, nil in a
    /// later round) and each version's label: the one the model gave it, and in round 1 of `@translate` into several
    /// languages each target's name, in the setting's order (spec rule 13); into one, its name where the model gave none.
    struct AIRows {
        var original: String?
        /// The languages round 1 translates into (none: it doesn't).
        var targets: [String]
        /// Each round's versions' places in its answer (`Composer.chatVersionPlaces`): a version hidden (it repeated
        /// another) leaves the others' targets as they are.
        var places: [[Int]] = []

        /// The label of `round`'s version shown `version`th.
        func label(round: Int, version shown: Int, of text: String) -> String {
            let own = AICommand.labelled(text).label
            guard round == 0, !targets.isEmpty else { return own }
            let version = places.first.flatMap { $0.indices.contains(shown) ? $0[shown] : nil } ?? shown
            if targets.count > 1 { return targets.indices.contains(version) ? targets[version] : own }
            return own.isEmpty && version < 3 ? targets[0] : own
        }
    }

    /// `composer`'s AI command conversation's `AIRows`.
    func aiRows(_ composer: Composer) -> AIRows {
        AIRows(original: composer.refinements.isEmpty ? composer.originalText : nil,
               targets: aiTargets(composer).map { t.name($0, typing: config.typedChinese) }, places: composer.chatVersionPlaces)
    }

    /// The languages a preset's round 1 translates `composer`'s text into (`AICommand.spec`): none for `@improve` alone or
    /// a prompt command.
    func aiTargets(_ composer: Composer) -> [OutputLanguage] {
        guard let command = composer.activeCommand, let preset = command.preset else { return [] }
        var (mode, text) = WritingMode.parse(command, composer.sentText, trigger: config.commandTrigger,
                                             offered: Command.preset(preset.other, in: composer.commands)?.name)
        if mode == .improve, config.improveTranslates { mode = .both }
        guard mode != .improve else { return [] }
        return AICommand.targets(mode, text: composer.selectionInUse ?? text, config: config)
    }

    /// The header of an AI command's conversation: "@improve · 润色", "@translate · 翻译成英文、日语" in round 1 (its summary,
    /// a prompt command's own, or the name alone with none), then "@improve · 第 2 轮".
    func aiChatTitle(_ composer: Composer) -> String {
        guard let command = composer.activeCommand else { return "" }
        let name = config.commandTrigger + command.name
        guard composer.chatRound == 1 else { return name + " · " + roundName(composer.chatRound) }
        let targets = aiTargets(composer).map { t.name($0, typing: config.typedChinese) }
        let what: String?
        switch command.preset {
        case .improve? where targets.isEmpty: what = command.presetSummary ?? t.tr("润色", "Polish")
        case .some: what = targets.isEmpty ? nil : t.tr("翻译成\(targets.joined(separator: "、"))", "Translate into \(targets.joined(separator: ", "))")
        case nil: what = command.custom?.summary
        }
        return what.flatMap { $0.isEmpty ? nil : name + " · " + $0 } ?? name
    }

    /// While an AI command's round 1 is asked: a preset's "AI 翻译中…" (into another language) or "AI 润色中…", as before
    /// 0.7.8; any other "AI 回答中…".
    func aiLoading(_ composer: Composer) -> String {
        guard composer.activeCommand?.preset != nil, composer.chatRound == 1 else { return t.tr("AI 回答中…", "Answering…") }
        return aiTargets(composer).isEmpty ? t.tr("AI 润色中…", "Polishing…") : t.tr("AI 翻译中…", "Translating…")
    }

    /// What an earlier round of an AI command says it did, when its answer was only versions: "给了 3 种说法".
    func aiSaid(_ versions: Int) -> String {
        versions == 1 ? t.tr("给了 1 种说法", "Gave 1 version") : t.tr("给了 \(versions) 种说法", "Gave \(versions) versions")
    }

    /// The digits that pick in an AI command's conversation, as the footer says them: "0–3" in round 1 (`0` the original),
    /// "1–2" after it.
    func aiPickDigits(_ picks: [Composer.Choice]) -> String {
        let digits = picks.compactMap { Int($0.label) }.filter { $0 <= 9 }
        guard let low = digits.min(), let high = digits.max() else { return "1" }
        return low == high ? String(low) : "\(low)–\(high)"
    }
}
