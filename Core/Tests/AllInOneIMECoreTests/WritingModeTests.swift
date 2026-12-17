import Foundation
import Testing
@testable import AllInOneIMECore

struct WritingModeTests {
    func config(_ outputs: [OutputLanguage]) -> Config {
        var config = Config.default
        config.setOrder(outputs)
        return config
    }

    @Test func theCommandsAndBothTogether() {
        #expect(WritingMode.parse(.improve, "你好") == (.improve, "你好"))
        #expect(WritingMode.parse(nil, "你好") == (.improve, "你好"))
        #expect(WritingMode.parse(.translate, "你好") == (.translate, "你好"))
        // Written together, either way round: one request with both.
        #expect(WritingMode.parse(.translate, "@improve 牛的啊") == (.both, "牛的啊"))
        #expect(WritingMode.parse(.improve, "@translate 牛的啊") == (.both, "牛的啊"))
        #expect(WritingMode.parse(.improve, "牛的啊 @translate") == (.both, "牛的啊"))
        // The setting: @improve alone does both; @translate stays as it is.
        #expect(WritingMode.parse(.improve, "你好", improveTranslates: true) == (.both, "你好"))
        #expect(WritingMode.parse(.translate, "你好", improveTranslates: true) == (.translate, "你好"))
        #expect(try! JSONDecoder().decode(Config.self, from: Data("{}".utf8)).improveTranslates == false)
        // An address or a word that only contains the name isn't the command.
        #expect(WritingMode.parse(.improve, "mail a@translate.com") == (.improve, "mail a@translate.com"))
    }

    @Test func whatEachModeAsksFor() {
        let three = config([OutputLanguage("ja"), .english, .chinese])
        // @improve: polished in the sentence's own language; nothing translated, and no rewrite styles (0.7.8: the versions
        // it gives are its prompt's).
        let improve = WritingPlan.make(.improve, text: "牛的啊", config: three)
        #expect(improve.versions == .chinese && improve.translations.isEmpty && improve.styles.isEmpty)
        #expect(AICommand.targets(.improve, text: "牛的啊", config: three).isEmpty)
        // @translate: a version in each added language but the sentence's own, in the user's order; no styles.
        let translate = WritingPlan.make(.translate, text: "牛的啊", config: three)
        #expect(translate.versions == nil && translate.translations == [OutputLanguage("ja"), .english] && translate.styles.isEmpty)
        #expect(AICommand.targets(.translate, text: "牛的啊", config: three) == [OutputLanguage("ja"), .english])
        // One language to translate into: three versions in it.
        let one = WritingPlan.make(.translate, text: "牛的啊", config: config([.english, .chinese]))
        #expect(one.versions == .english && one.translations.isEmpty)
        #expect(AICommand.targets(.translate, text: "牛的啊", config: config([.english, .chinese])) == [.english])
        // Both: the translations, then @improve's versions.
        let both = WritingPlan.make(.both, text: "牛的啊", config: three)
        #expect(both.translations == [OutputLanguage("ja"), .english] && both.styles.isEmpty)
        #expect(AICommand.targets(.both, text: "牛的啊", config: three) == [OutputLanguage("ja"), .english])
        // Nothing else to translate into: polished instead.
        let only = WritingPlan.make(.translate, text: "牛的啊", config: config([.chinese]))
        #expect(only.versions == .chinese && only.translations.isEmpty)
        #expect(AICommand.targets(.translate, text: "牛的啊", config: config([.chinese])).isEmpty)
    }

    @Test func oneRequestForSeveralLanguages() {
        let three = config([OutputLanguage("ja"), .english, .chinese])
        let request = Prompt.request(for: "牛的啊", mode: .both, config: three)
        let system = request.system.first?.text ?? ""
        // A version in each language translated into, in the user's order (not the sentence's own), then @improve's.
        #expect(system.contains("Target languages, in this order: Japanese, English. Give one version per target language, in this order.")
                && system.contains("Give the translations first"))
        #expect(system.contains(PresetCommand.improve.defaultPrompt(language: AICommand.promptLanguage)))
        // Examples need Japanese, which they aren't written in: the sentence goes alone.
        #expect(request.messages.count == 1)
        // English and Chinese only: the examples are answered the same way (a version per language).
        let two = Prompt.request(for: "牛的啊", mode: .translate, config: config([.english, OutputLanguage("zh-Hant"), .chinese]))
        #expect(two.messages.count == 1)
        let polish = Prompt.request(for: "牛的啊", mode: .improve, config: three)
        let polishSystem = polish.system.first?.text ?? ""
        #expect(polishSystem.contains("It is written in Simplified Chinese; keep that language") && !polishSystem.contains("Target language")
                && polish.messages.count > 1)

        let answer = "EN: That's awesome\nJA: すごいね\nSTYLE_POLISH: 太厉害了\nZH: 牛\nSTYLE_CONCISE: 牛"
        let parsed = CandidateParser.parse(answer, isFinal: true, output: nil, translations: [OutputLanguage("ja"), .english])
        // In the user's order, whatever order the model answered in; a line in another language is ignored.
        #expect(parsed.translations.map(\.language.code) == ["ja", "en"] && parsed.translations.map(\.line.text) == ["すごいね", "That's awesome"])
        #expect(parsed.versions.isEmpty && parsed.rewrites.map(\.style) == ["润色", "简洁"])
    }

    /// Korean, Hindi and French are told apart from English: @improve keeps them, @translate translates them into
    /// English too.
    @Test func koreanHindiAndFrenchKeepTheirLanguage() {
        #expect(Language.of("오늘 몸이 좀 안 좋아요") == .korean && Language.of("ㅋㅋ") == .korean)
        #expect(Language.of("आज मेरी तबीयत ठीक नहीं है") == .hindi)
        #expect(Language.of("我check一下") == .chinese && Language.of("check it") == .english)
        // French only for someone who types it, and only when the words are French.
        #expect(Language.of("je me sens pas très bien") == .english)
        #expect(Language.of("je me sens pas très bien", french: true) == .french)
        #expect(Language.of("this bug is blocker, your team need fix it asap", french: true) == .english)
        var french = config([.english, .chinese])
        french.inputLanguages = [.english, .french]
        #expect(french.language(of: "on se voit demain ?") == .french)

        let outputs = config([.english, OutputLanguage("ja"), .chinese])
        for (text, code) in [("오늘 몸이 좀 안 좋아요", "ko"), ("आज मेरी तबीयत ठीक नहीं है", "hi")] {
            let improve = WritingPlan.make(.improve, text: text, config: outputs)
            #expect(improve.input.code == code && improve.versions?.code == code)
            let translate = WritingPlan.make(.translate, text: text, config: outputs)
            #expect(translate.translations == [.english, OutputLanguage("ja"), .chinese])
        }
        var frenchOutputs = outputs
        frenchOutputs.inputLanguages = [.english, .french]
        #expect(WritingPlan.make(.improve, text: "on se voit demain ?", config: frenchOutputs).versions == OutputLanguage("fr"))

        // The request says the sentence is Korean, to be kept so; nothing is translated.
        let korean = Prompt.request(for: "오늘 몸이 좀 안 좋아요", mode: .improve, config: outputs).system.first?.text ?? ""
        #expect(korean.contains("It is written in Korean; keep that language and its characters"))
        #expect(!korean.contains("Target language"))
        // Chinese as before.
        let chinese = Prompt.request(for: "牛的啊", mode: .improve, config: outputs).system.first?.text ?? ""
        #expect(chinese.contains("It is written in Simplified Chinese; keep that language and its characters"))
    }

    /// The labels, in English, of the versions a preset in `mode` asks for under `plan`: the translations' (three in the
    /// one language translated into, or one in each, by its name), then `@improve`'s three by its default prompt.
    func labels(_ mode: WritingMode, _ plan: WritingPlan) -> [String] {
        let translations = mode == .improve ? []
            : (plan.versions.map { Array(repeating: $0.name(in: "en"), count: 3) } ?? []) + plan.translations.map { $0.name(in: "en") }
        return translations + (mode == .translate ? [] : ["Natural", "Formal", "Short"])
    }

    /// The examples a Korean, Hindi or French sentence gets are answered with exactly the versions asked of it: three EN
    /// lines in an example where it asks for an EN and a ZH line made the model leave ZH out. The Chinese and English
    /// sentences keep theirs, each answered as its own sentence would be. (0.7.8: versions in the block, labelled.)
    @Test func exampleAnswersHaveTheLinesTheRequestAsksFor() {
        let sentences: [(String, Language)] = [("牛的啊", .chinese), ("this is a blocker bug your team need fix it asap", .english),
                                                ("오늘 몸이 좀 안 좋아요", .korean), ("आज मेरी तबीयत ठीक नहीं है", .hindi),
                                                ("on se voit demain soir ?", .french)]
        let outputs: [[OutputLanguage]] = [[.english], [.chinese], [.english, .chinese], [.chinese, .english],
                                           [.english, OutputLanguage("ja"), .chinese], [OutputLanguage("ja")],
                                           [OutputLanguage("fr"), .english], [OutputLanguage("ko"), .english, .chinese]]
        var checked = 0
        for (text, language) in sentences {
            for output in outputs {
                var c = config(output)
                c.inputLanguages = [.english, .chinese, .french, .korean, .hindi]
                #expect(c.language(of: text) == language)
                for mode in [WritingMode.improve, .translate, .both] {
                    let request = AICommand.request(AICommand.spec(mode, text: text, config: c, language: "en"), input: text, config: c)
                    #expect(request.system.first?.text.contains("```" + QuestionChat.Drafts.tag) == true)
                    let asked = labels(mode, WritingPlan.make(mode, text: text, config: c))
                    let examples = request.messages.dropLast()
                    for (question, answer) in zip(examples.filter { $0.role == "user" }, examples.filter { $0.role == "assistant" }) {
                        let written = AICommand.round(question: "", written: answer.content.first?.text ?? "", complete: true)
                        let versions = written.versions.map { AICommand.labelled($0).label }
                        if language == .chinese || language == .english {
                            #expect(versions == labels(mode, WritingPlan.make(mode, text: question.content.first?.text ?? "", config: c)))
                        } else {
                            #expect(versions == asked, "\(text) \(output.map(\.code)) \(mode): \(versions) for \(asked)")
                        }
                        checked += 1
                    }
                }
            }
        }
        #expect(checked > 0)
        // With English and Chinese, a Korean sentence asks for a version in each, and gets no example of three in English.
        let korean = Prompt.request(for: "오늘 몸이 좀 안 좋아요", mode: .translate, config: config([.english, .chinese]))
        #expect(AICommand.targets(.translate, text: "오늘 몸이 좀 안 좋아요", config: config([.english, .chinese])) == [.english, .chinese]
                && korean.messages.count == 1)
    }

    @Test func indianLanguages() {
        let codes = ["hi", "bn", "te", "mr", "ta", "gu", "kn", "ml", "pa", "ur"]
        let languages = codes.map(OutputLanguage.init)
        #expect(languages.allSatisfy(OutputLanguage.catalog.contains))
        #expect(languages.map { $0.name(chinese: true) }
                == ["印地语", "孟加拉语", "泰卢固语", "马拉地语", "泰米尔语", "古吉拉特语", "卡纳达语", "马拉雅拉姆语", "旁遮普语", "乌尔都语"])
        #expect(languages.map { $0.name(chinese: false) }
                == ["Hindi", "Bengali", "Telugu", "Marathi", "Tamil", "Gujarati", "Kannada", "Malayalam", "Punjabi", "Urdu"])
        #expect(OutputLanguage("hi").promptName == "Hindi (Devanagari script)" && OutputLanguage("pa").promptName == "Punjabi (Gurmukhi script)")
        // Every tag in the catalog is its own, and none is read as a rewrite style.
        let tags = OutputLanguage.catalog.map(\.tag)
        #expect(Set(tags).count == tags.count && tags.allSatisfy { RewriteStyle.forTag($0) == nil })
        let answer = codes.map { "\($0.uppercased()): line \($0)" }.joined(separator: "\n") + "\nSTYLE_CONCISE: short"
        let parsed = CandidateParser.parse(answer, isFinal: true, output: nil, translations: languages)
        #expect(parsed.translations.map(\.language) == languages && parsed.translations.map(\.line.text) == codes.map { "line \($0)" })
        // A new user's system language.
        #expect(OutputLanguage.preferred(from: ["en-IN", "hi-IN"])?.code == "hi")
        #expect(OutputLanguage.preferred(from: ["bn-BD"])?.code == "bn" && OutputLanguage.preferred(from: ["pa-Guru-IN"])?.code == "pa")
        #expect(OutputLanguage.preferred(from: ["ur_PK"])?.code == "ur" && OutputLanguage.preferred(from: ["ta-LK", "en"])?.code == "ta")
    }

    /// Hinglish typed in Latin letters reads as English, so Hindi is a target, not "already in that
    /// language": the request asks for Devanagari.
    @Test func romanizedHindiIsTranslatedIntoDevanagari() {
        let hindi = config([.english, OutputLanguage("hi")])
        let plan = WritingPlan.make(.translate, text: "aap kaise ho", config: hindi)
        #expect(plan.input == .english && plan.versions == OutputLanguage("hi") && plan.translations.isEmpty)
        let system = Prompt.request(for: "aap kaise ho", mode: .translate, config: hindi).system.first?.text ?? ""
        #expect(system.contains("Target language: Hindi (Devanagari script). Give 3 versions in Hindi (Devanagari script)."))
        // Several targets: each named with its script.
        let several = Prompt.request(for: "aap kaise ho", mode: .translate,
                                     config: config([OutputLanguage("hi"), OutputLanguage("ta"), .chinese]))
        let text = several.system.first?.text ?? ""
        #expect(text.contains("Target languages, in this order: Hindi (Devanagari script), Tamil (Tamil script), "))
        // Without them no script is named.
        let japanese = Prompt.request(for: "aap kaise ho", mode: .translate, config: config([OutputLanguage("ja")]))
        let japaneseText = japanese.system.first?.text ?? ""
        #expect(!japaneseText.isEmpty && !japaneseText.contains("script"))
    }
}
