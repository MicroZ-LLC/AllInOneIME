import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

// Acceptance tests asked for by the review of PR #339 (the UI cleanup of 0.7.9, round 1), written by a separate agent
// (AGENTS.md rule 11): the implementer never edits this file; if a test looks wrong, say so in the PR.
//
// 1. The conversation's title names the AI that answered (R3 took who answered out of the footer's detail, so the title
//    is the one place left): a conversation answered by one session's CLI keeps that name after the session set in the
//    settings changes.
// 2. R4.2, refined: the line under Ask AI's rows goes only where it repeats them. With ⏎ the action key it said "⏎ → ask"
//    beside rows that say "do it ⏎": gone (Cleanup079HeaderAndRepeatsAcceptanceTests). With Space the action key in
//    English mode it says "Space twice → …", which the rows' keycap doesn't: it stays.
// 3. Keycaps in every interface language: in each catalog language, each part of a footer is drawn as the English one
//    is (`PanelModel.footerHints`): the same key, then only the action's words, nothing of the keys or of the words
//    between them left in them ("→ ou Esc fermer" drawn as [→] "ou Esc fermer" is wrong; [Esc] "fermer" is right). How
//    (the catalog writing "/" and key names the parser knows, or the parser learning the language's connectors and key
//    names) is the implementer's.
// 4. One word per action in each language: every footer with "↑↓ choose" says the word after ↑↓ the same way in a
//    language, and that word is not the word the same footer uses for "pick"; and in a footer with both ⌫ delete and
//    Esc clear, the two words differ.
//
// The catalog is Core/Resources/Localizable.xcstrings, read from this file's place: its keys are the English, each
// language's text under `localizations`; the Simplified Chinese is the key's `comment` (the `tr("中文", …)` text).
// A footer is a key with "Esc" and " · " (as the R2 sweep reads them); "%@" and "%1$@" (keys: the action key, ⏎, ⌫ on
// the Mac) are put in as "⏎" before a footer is read. Parts are matched to the English ones by their place, which every
// translation keeps today.
// Where the spec decides otherwise: zh 「数字选择」 (digits pick) stays beside 「↑↓ 选择」 (the word list); a pick word is
// told apart as a whole word (split at spaces), so it doesn't flag it. "⏎ pick from a list" (@open's "list them to pick
// from") is not the action "pick" (a key takes a row) and is left out.
@Suite(MacTerms())
struct Cleanup079ReviewAcceptanceTests {
    let at = KeyEvent(keyCode: 0x13, characters: "@", charactersIgnoringModifiers: "@", modifiers: .shift)
    let tab = KeyEvent(keyCode: VirtualKey.tab, characters: "\t")

    func type(_ s: String, _ c: Composer) {
        for ch in s { _ = c.handleKeyDown(ch == " " ? spaceKey : k(String(ch))) }
    }

    // MARK: - 1. The title names who answered

    /// "@question what is rust" ⏎ with the input method's session of `agent` set, answered.
    func asked(session agent: SessionAgent) throws -> Composer {
        let c = Composer(engine: FakeEngine(), actionKey: .enter)
        c.remembersQuestions = false
        c.questionSession = true
        c.questionSessionAgent = agent
        c.setInputMode(.english)
        c.commands = Command.catalog([])
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type("whatisrust", c)
        _ = c.handleKeyDown(enterKey)
        _ = c.receive(ConversionResult(versions: [CandidateLine("A language.")]), isFinal: true, id: 1)
        try #require(c.isQuestionChat, "the premise: the conversation answered")
        return c
    }

    @Test(arguments: [(SessionAgent.kiro, SessionAgent.claude), (.claude, .kiro), (.codex, .claude)])
    func theTitleNamesTheAgentThatAnswered(_ answered: SessionAgent, _ setNow: SessionAgent) throws {
        let c = try asked(session: answered)
        let answer = PanelPresenter.Answer(by: QuestionBackend(answered))
        for language in ["en", "zh-Hans"] {
            let presenter = PanelPresenter(config: .default, language: language, terms: .mac, elapsed: 1, answer: answer)
            let before = presenter.model(for: c).chat?.title ?? ""
            #expect(before == answered.shortName, "\(language): answered by \(answered): \(before)")
            // The session set in the settings changes while the conversation is open.
            c.questionSessionAgent = setNow
            let after = presenter.model(for: c).chat?.title ?? ""
            #expect(after == answered.shortName && !after.contains(setNow.shortName),
                    "\(language): answered by \(answered.shortName), \(setNow.shortName) set now: the title says \"\(after)\"")
            c.questionSessionAgent = answered
        }
    }

    /// A guard: where the AI provider answered in place of the session, the title is the model's name.
    @Test func whenTheProviderAnsweredForTheSessionTheTitleIsTheModel() throws {
        let c = try asked(session: .kiro)
        for language in ["en", "zh-Hans"] {
            let presenter = PanelPresenter(config: .default, language: language, terms: .mac, elapsed: 1,
                                           note: "Kiro couldn't answer", answer: .init(by: .provider))
            let title = presenter.model(for: c).chat?.title ?? ""
            #expect(title == presenter.modelName && !title.contains("Kiro"), "\(language): \(title)")
        }
    }

    // MARK: - 2. The hint under Ask AI's rows stays where it says more than they do

    @Test func withSpaceTheActionKeyTheHintUnderAskAIsRowsStays() throws {
        let c = Composer(engine: FakeEngine(), actionKey: .space)
        c.setInputMode(.english)
        c.commands = Command.catalog([])
        c.readsFrontContext = { true }
        _ = c.handleKeyDown(at)
        type("question", c)
        _ = c.handleKeyDown(tab)
        type("move the meeting", c)  // more than one Latin token: a request that may take the window
        try #require(!c.questionAskRows.isEmpty && !c.aheadSaysUnreadable, "the premise: Ask AI's rows offered: \(c.draft)")
        try #require(!c.spaceActs, "the premise: in English mode Space types a space; Space twice runs it")
        for (language, words) in [("en", "Space twice"), ("zh-Hans", "连按两次空格")] {
            let status = PanelPresenter(config: .default, language: language, terms: .mac).model(for: c).status
            let said: String = if case let .hint(text) = status { text } else { "" }
            #expect(said.contains(words), "\(language): the line under the rows says how Space runs it (\"\(words) → …\"): \(status)")
        }
    }

    // MARK: - The catalog

    struct Footer {
        /// The English footer, "%@" put in as "⏎".
        var english: String
        /// Each language's, the same way: the catalog's, and "zh-Hans" from the key's comment.
        var languages: [String: String]
    }

    static let catalogURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/Localizable.xcstrings")

    static func filled(_ text: String) -> String {
        text.replacingOccurrences(of: #"%(\d+\$)?@"#, with: "⏎", options: .regularExpression)
    }

    /// Every footer of the catalog (a key with "Esc" and " · ").
    static func footers() throws -> [Footer] {
        let data = try Data(contentsOf: catalogURL)
        let root = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try #require(root["strings"] as? [String: Any])
        return strings.keys.sorted().compactMap { key -> Footer? in
            guard key.contains("Esc"), key.contains(" · "), let entry = strings[key] as? [String: Any] else { return nil }
            var languages: [String: String] = [:]
            for (language, value) in entry["localizations"] as? [String: Any] ?? [:] where language != "en" {
                if let unit = (value as? [String: Any])?["stringUnit"] as? [String: Any], let text = unit["value"] as? String {
                    languages[language] = filled(text)
                }
            }
            if let chinese = entry["comment"] as? String, chinese.unicodeScalars.contains(where: { $0.value >= 0x4E00 && $0.value <= 0x9FFF }) {
                languages["zh-Hans"] = filled(chinese)
            }
            return Footer(english: filled(key), languages: languages)
        }
    }

    static func parts(_ footer: String) -> [String] { footer.components(separatedBy: " · ") }

    /// One part of a footer read as the Mac draws it: its key and its words (none: no key).
    static func keycap(_ part: String) -> PanelModel.Hint? {
        var model = PanelModel()
        model.footer = part
        return model.footerHints.hints.first { !$0.key.isEmpty }
    }

    // MARK: - 3. Every part's keys drawn in every language

    /// How many tokens at the start of an English part are its keys and the words between them ("→ or Esc close": 3,
    /// "⏎ / Tab / Space pick": 5, "← → page": 2), and the place of each key among them.
    static func englishKeys(_ part: String) -> (length: Int, places: [String: Int]) {
        let tokens = part.split(separator: " ").map(String.init)
        var places: [String: Int] = [:], index = 0
        if tokens.count >= 2, tokens[0] == "←", tokens[1] == "→" {
            places["← →"] = 0
            index = 2
        }
        if places.isEmpty {
            guard let first = tokens.first, PanelModel.isKey(Substring(first)) else { return (0, [:]) }
            places[first] = 0
            index = 1
        }
        while index + 1 < tokens.count, ["/", "or", "或"].contains(tokens[index]), PanelModel.isKey(Substring(tokens[index + 1])) {
            places[tokens[index + 1]] = index + 1
            index += 2
        }
        return (index, places)
    }

    /// Every part of every footer, in every catalog language, is drawn as the English one is (`PanelModel.footerHints`,
    /// the part read alone): the same key, and after it the translation's words for the action only, nothing of the keys
    /// before them, no word between two keys. The key drawn may be the English key's name ("Esc", "Space") or the
    /// translation's name for it, in the same place among the part's keys ("Espace"); the words drawn are the
    /// translation's tokens after as many as the English part has keys and words between them.
    @Test func everyLanguageDrawsEachFootersKeysAsEnglishDoes() throws {
        let footers = try Self.footers()
        try #require(footers.count > 30, "the premise: the catalog's footers: \(footers.count)")
        var wrong: [String] = []
        for footer in footers {
            let english = Self.parts(footer.english)
            for (index, part) in english.enumerated() {
                guard let drawnInEnglish = Self.keycap(part) else { continue }  // a part without a key drawn (↑↓, digits, words)
                let (length, places) = Self.englishKeys(part)
                guard let place = places[drawnInEnglish.key] else {
                    Issue.record("the premise: English \"\(part)\" draws [\(drawnInEnglish.key)], not one of its keys \(places)")
                    continue
                }
                for (language, text) in footer.languages.sorted(by: { $0.key < $1.key }) {
                    let translated = Self.parts(text)
                    guard translated.count == english.count else {
                        wrong.append("\(language): \"\(text)\" has \(translated.count) parts, English \(english.count): \"\(footer.english)\"")
                        continue
                    }
                    let tokens = translated[index].split(separator: " ").map(String.init)
                    let ownName = drawnInEnglish.key == "← →" ? "← →" : tokens.indices.contains(place) ? tokens[place] : ""
                    let words = tokens.count > length ? tokens[length...].joined(separator: " ") : ""
                    let drawn = Self.keycap(translated[index])
                    let right = drawn.map { [drawnInEnglish.key, ownName].contains($0.key) && $0.text == words && !words.isEmpty } ?? false
                    if !right {
                        wrong.append("\(language): \"\(translated[index])\" draws \(drawn.map { "[\($0.key)] \"\($0.text)\"" } ?? "no key"); "
                                     + "English \"\(part)\" draws [\(drawnInEnglish.key)] \"\(drawnInEnglish.text)\" (in \"\(text)\")")
                    }
                }
            }
        }
        for line in wrong { Issue.record("not drawn as in English: \(line)") }
    }

    // MARK: - 4. One word per action in each language

    /// The words of a part after its keys ("⏎ / Tab elegir destinatario": "elegir destinatario"), its connectors
    /// ("/", "or" and the language's, a word between two keys) left out with the keys.
    static func words(_ part: String) -> String {
        let tokens = part.split(separator: " ")
        var start = 0
        while start < tokens.count {
            let between = start > 0 && start + 1 < tokens.count && PanelModel.isKey(tokens[start - 1]) && PanelModel.isKey(tokens[start + 1])
            guard PanelModel.isKey(tokens[start]) || tokens[start] == "/" || between else { break }
            start += 1
        }
        return tokens[start...].joined(separator: " ")
    }

    /// The word after "↑↓" in a part that starts with it ("↑↓ seleccionar": "seleccionar").
    static func afterArrows(_ part: String) -> String? {
        part.hasPrefix("↑↓ ") ? String(part.dropFirst(3)).trimmingCharacters(in: .whitespaces) : nil
    }

    @Test func everyLanguageSaysChooseOneWayAndApartFromPick() throws {
        let footers = try Self.footers().filter { $0.english.contains("↑↓ choose") }
        try #require(footers.count >= 10, "the premise: the footers with ↑↓ choose: \(footers.count)")
        var said: [String: [String: [String]]] = [:]  // language → word → the footers
        var clashes: [String] = []
        for footer in footers {
            let english = Self.parts(footer.english)
            // English parts that pick a row ("⏎ / Tab pick", "Digits pick", "⏎ pick the recipient").
            let picks = english.indices.filter {
                english[$0].split(separator: " ").contains("pick") && !english[$0].contains("pick from")
            }
            for (language, text) in footer.languages {
                let translated = Self.parts(text)
                guard let choose = translated.lazy.compactMap(Self.afterArrows).first else {
                    clashes.append("\(language): no \"↑↓ …\" in \"\(text)\" (English \"\(footer.english)\")")
                    continue
                }
                said[language, default: [:]][choose, default: []].append(text)
                guard translated.count == english.count else { continue }
                for index in picks where Self.words(translated[index]).split(separator: " ").contains(Substring(choose)) {
                    clashes.append("\(language): \"\(choose)\" is both ↑↓'s word and pick's (\"\(translated[index])\") in \"\(text)\"")
                }
            }
        }
        let several = said.filter { $0.value.count > 1 }.sorted { $0.key < $1.key }.map { language, words in
            "\(language): " + words.map { "\"\($0.key)\" ×\($0.value.count)" }.sorted().joined(separator: ", ")
                + " (e.g. " + words.map { "\"\($0.value[0])\"" }.sorted().joined(separator: "; ") + ")"
        }
        #expect(several.isEmpty, "↑↓ choose said in more than one way:\n\(several.joined(separator: "\n"))")
        #expect(clashes.isEmpty, "\(clashes.joined(separator: "\n"))")
    }

    /// ⌫'s "delete" (a character) and Esc's "clear" (all that was typed) are two actions: each said one way in a
    /// language, and never with the other's word (French says 「effacer」 for both today, and 「supprimer」 too for ⌫).
    @Test func deleteAndClearAreTwoWordsInEveryLanguage() throws {
        var deletes: [String: [String: [String]]] = [:], clears: [String: [String: [String]]] = [:]  // language → word → footers
        for footer in try Self.footers() {
            let english = Self.parts(footer.english)
            let delete = english.indices.filter { Self.words(english[$0]) == "delete" }
            let clear = english.indices.filter { english[$0] == "Esc clear" }
            guard !delete.isEmpty || !clear.isEmpty else { continue }
            for (language, text) in footer.languages {
                let translated = Self.parts(text)
                guard translated.count == english.count else { continue }
                for index in delete { deletes[language, default: [:]][Self.words(translated[index]), default: []].append(text) }
                for index in clear { clears[language, default: [:]][Self.words(translated[index]), default: []].append(text) }
            }
        }
        try #require(!deletes.isEmpty && !clears.isEmpty, "the premise: footers with ⌫ delete and with Esc clear")
        var wrong: [String] = []
        for (language, words) in deletes.sorted(by: { $0.key < $1.key }) {
            if words.count > 1 {
                wrong.append("\(language): ⌫ delete said " + words.keys.sorted().map { "\"\($0)\"" }.joined(separator: ", "))
            }
            for word in words.keys where clears[language]?[word] != nil {
                wrong.append("\(language): \"\(word)\" is both ⌫ delete (\(words[word]?.first ?? "")) and Esc clear (\(clears[language]?[word]?.first ?? ""))")
            }
        }
        #expect(wrong.isEmpty, "delete and clear:\n\(wrong.joined(separator: "\n"))")
    }
}
