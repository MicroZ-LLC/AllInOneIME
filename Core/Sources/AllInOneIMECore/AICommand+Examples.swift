import Foundation

extension AICommand {
    /// A few-shot example of a preset's round 1: a sentence and the block of versions it gets (`Prompt.examples`).
    public struct Example: Equatable, Sendable {
        public var input: String
        public var answer: String
    }

    /// The examples of a preset in `mode` on a sentence its plan (`WritingPlan`) is `plan` for, as the requests had them
    /// before 0.7.8, now in the `drafts` block: each answered as the sentence would be (its own language decides what is
    /// polished and what translated), those needing a language they aren't written in left out; for Apple's on-device
    /// model only those answered with the same versions in the same language (it is small: examples in another language
    /// lead it astray), and a Chinese one in the characters the sentence is in. None where the user wrote a prompt of
    /// their own (the examples would contradict it). Labels in the interface language `language`.
    static func examples(_ mode: WritingMode, plan: WritingPlan, config: Config, language: String) -> [Example] {
        let improve = mode == .translate ? [] : improveStyles(config, language: language)
        let translateOwn = mode != .improve && config.preset(.translate, language: promptLanguage).prompt
            != PresetCommand.translate.defaultPrompt(language: promptLanguage)
        guard let improve, !translateOwn else { return [] }
        let apple = config.provider == .apple
        let mixed = (plan.input.isChinese || plan.input == .english) && !apple
        let typedChinese = plan.input.isChinese ? plan.input : config.typedLanguage(.chinese)
        return Prompt.examples.indices.compactMap { index in
            let typed = typedChinese.written(Prompt.examples[index].input)
            let written = config.language(of: typed)
            let examplePlan = WritingPlan.make(mode, input: written == .chinese ? typedChinese : config.typedLanguage(written), config: config)
            guard mixed || examplePlan.lineTags == plan.lineTags && (!apple || examplePlan.input == plan.input),
                  let answer = exampleAnswer(index, mode: mode, plan: examplePlan, improve: improve, language: language) else { return nil }
            return Example(input: typed, answer: answer)
        }
    }

    /// What `@improve`'s examples show: the rewrite style whose example rewrites are each version, with its label: by
    /// default natural, more formal, shorter (the Polish, Formal and Concise rewrites); with an earlier version's styles
    /// (`Config.migratedImprovePrompt`), those (none: three polished versions). Nil: a prompt of the user's own.
    static func improveStyles(_ config: Config, language: String) -> [(label: String, style: RewriteStyle)]? {
        let prompt = config.preset(.improve, language: promptLanguage).prompt, t = InterfaceWords(language: language)
        if prompt == PresetCommand.improve.defaultPrompt(language: promptLanguage) {
            return [("润色", t.tr("自然", "Natural")), ("正式", t.tr("正式", "Formal")), ("简洁", t.tr("简短", "Short"))]
                .compactMap { name, label in RewriteStyle.named(name).map { (label, $0) } }
        }
        guard let migrated = config.migratedImprovePrompt(language: promptLanguage), prompt == migrated else { return nil }
        return RewriteStyle.resolve(config.rewriteStyles).map { ($0.name(in: language), $0) }
    }

    /// Example `index`'s block under `plan`: the translations first (three versions in the one target, or one in each),
    /// then `@improve`'s (`improve`: `improveStyles`); nil when the example isn't written in a language it needs.
    static func exampleAnswer(_ index: Int, mode: WritingMode, plan: WritingPlan, improve: [(label: String, style: RewriteStyle)],
                              language: String) -> String? {
        let example = Prompt.examples[index], t = InterfaceWords(language: language)
        var versions: [(label: String, text: String)] = []
        if mode != .improve {
            if let one = plan.versions {
                guard let texts = example.versions(in: one) else { return nil }
                versions += texts.map { (one.name(in: language), $0) }
            }
            for target in plan.translations {
                guard let first = example.versions(in: target)?.first else { return nil }
                versions.append((target.name(in: language), first))
            }
        }
        if mode != .translate {
            versions += improve.map { ($0.label, plan.input.written($0.style.exampleRewrites[index])) }
            if improve.isEmpty {
                guard let texts = example.versions(in: plan.input) else { return nil }
                versions += texts.map { (t.tr("润色", "Polished"), $0) }
            }
        }
        guard !versions.isEmpty else { return nil }
        return QuestionChat.Drafts.text("", versions: versions.map { "label: \($0.label)\n\($0.text)" })
    }
}
