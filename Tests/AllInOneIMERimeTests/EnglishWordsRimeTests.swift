@testable import AllInOneIMECore
import Foundation
import Testing
@testable import AllInOneIMERime

extension RimeEngineTests {

    @Test func rimeIcesDictionaryIsReadFromThePack() throws {
        let started = Date()
        let read = try #require(EnglishDictionary.load(rimeData: RimeFixture.sharedData))
        print("rime-ice's English dictionary: \(read.count) words in \(String(format: "%.3f", Date().timeIntervalSince(started)))s")
        #expect(read.count > 20000)
        #expect(read.contains("hello") && read.contains("OpenRouter") && read.contains("GitHub Pages"))
        #expect(!read.contains("bedrock"))
        #expect(try englishDictionary().count == read.count)
    }

    @Test func theCuratedWordsAreWhatRimeIceLacks() throws {
        let dictionary = try englishDictionary()
        let curated = EnglishWords.curated
        #expect(curated.count <= 300)
        #expect(Set(curated.map(EnglishWords.key)).count == curated.count, "each once")
        for word in curated {
            #expect(!dictionary.contains(word), "\(word): rime-ice has it")
            #expect(EnglishWords.word(word) == word, "\(word)")
            #expect(EnglishWords.key(word).count >= 3, "\(word)")
        }
    }

    @Test func pinyinIsRimeIces() throws {
        let table = try String(contentsOf: RimeFixture.sharedData.appendingPathComponent("cn_dicts/8105.dict.yaml"), encoding: .utf8)
        var syllables = Set<String>(), body = false
        for line in table.split(whereSeparator: \.isNewline) {
            if !body { body = line.trimmingCharacters(in: .whitespaces) == "..."; continue }
            let columns = line.split(separator: "\t")
            guard !line.hasPrefix("#"), columns.count > 1 else { continue }
            syllables.formUnion(columns[1].split(separator: " ").map(String.init))
        }
        #expect(syllables.count > 400)
        #expect(syllables.subtracting(Pinyin.syllables).isEmpty, "\(syllables.subtracting(Pinyin.syllables).sorted())")
        let schema = try String(contentsOf: RimeFixture.sharedData.appendingPathComponent("rime_ice.schema.yaml"), encoding: .utf8)
        #expect(unmodeledRules(schema).isEmpty, "\(unmodeledRules(schema))")
        let more = schema.replacingOccurrences(of: "\n  algebra:\n", with: "\n  algebra:\n    - fuzz/^zh/z/\n    - xform/^([nl])ue$/$1ve/\n")
        #expect(unmodeledRules(more) == ["fuzz/^zh/z/", "xform/^([nl])ue$/$1ve/"])
        let fewer = schema.replacingOccurrences(of: "    - erase/^m$/", with: "    # - erase/^m$/")
        #expect(unmodeledRules(fewer) == ["lacks erase/^m$/"])
        for (pattern, template) in Pinyin.abbreviations {
            let regex = try NSRegularExpression(pattern: pattern)
            for spelling in Pinyin.spellings {
                let abbreviated = regex.stringByReplacingMatches(in: spelling, range: NSRange(location: 0, length: spelling.utf16.count),
                                                                 withTemplate: template)
                #expect(Pinyin.initials.contains(abbreviated) || Pinyin.spellings.contains(abbreviated), "\(spelling): \(abbreviated)")
            }
        }
    }

    @Test func bedrockComesUpOnceLearned() throws {
        let session = try RimeFixture.session()
        let engine = EnglishWordsEngine(base: session, dictionary: try englishDictionary())
        var learned: [String] = []
        let once = EnglishWords.TypedOnce()
        engine.rawCommitted = { word in
            if EnglishWords.learnable(word, known: Set(engine.words.map(EnglishWords.key)), dictionary: engine.dictionary, hidden: []),
               once.again(word) {
                engine.words.append(word)
                learned.append(word)
            }
        }
        let composer = Composer(engine: engine, actionKey: .enter)
        typeLetters("bedrock", composer)
        #expect(!shown(composer).contains("bedrock"), "pinyin only: \(shown(composer))")
        #expect(commits(composer.handleKeyDown(enter)) == ["bedrock"])
        #expect(learned.isEmpty)
        typeLetters("bedrock", composer)
        #expect(commits(composer.handleKeyDown(enter)) == ["bedrock"])
        #expect(learned == ["bedrock"])
        typeLetters("bedrock", composer)
        #expect(shown(composer).first == "bedrock", "\(shown(composer))")
        #expect(commits(composer.handleKeyDown(space)) == ["bedrock"])
        typeLetters("bedro", composer)
        #expect(shown(composer).dropFirst().first == "bedrock", "second while longer: \(shown(composer))")
        _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.escape, characters: "\u{1B}"))
        for _ in 0..<2 {
            typeLetters("hello", composer)
            #expect(commits(composer.handleKeyDown(enter)) == ["hello"])
            typeLetters("nihao", composer)
            #expect(commits(composer.handleKeyDown(enter)) == ["nihao"])
        }
        #expect(learned == ["bedrock"])
    }

    @Test func arrowsOntoLibrimesCandidatesStayThere() throws {
        let engine = EnglishWordsEngine(base: try RimeFixture.session(), dictionary: try englishDictionary(),
                                        words: EnglishWords.offered(.default, jargon: []))
        let composer = Composer(engine: engine, actionKey: .enter)
        typeLetters("bedrock", composer)
        #expect(shown(composer).first == "Bedrock" && composer.engineState.highlighted == 0, "\(shown(composer))")
        let down = KeyEvent(keyCode: VirtualKey.down, characters: "\u{F701}")
        _ = composer.handleKeyDown(down)
        _ = composer.handleKeyDown(down)
        #expect(composer.engineState.highlighted == 2, "\(composer.engineState.preedit)")
        let second = try #require(composer.engineState.candidates.dropFirst(2).first?.text)
        let response = composer.handleKeyDown(space)
        let picked = commits(response).first ?? composer.engineState.preedit
        #expect(picked.hasPrefix(second) && !picked.contains("Bedrock"), "\(second): \(picked)")
        _ = composer.handleKeyDown(KeyEvent(keyCode: VirtualKey.escape, characters: "\u{1B}"))
    }

    @Test func theCuratedWordsAmongLibrimesOwn() throws {
        let engine = EnglishWordsEngine(base: try RimeFixture.session(), dictionary: try englishDictionary(),
                                        words: EnglishWords.offered(.default, jargon: []))
        let composer = Composer(engine: engine, actionKey: .enter)
        typeLetters("bedrock", composer)
        #expect(shown(composer).first == "Bedrock", "\(shown(composer))")
        #expect(commits(composer.handleKeyDown(space)) == ["Bedrock"])
        typeLetters("sagem", composer)
        #expect(shown(composer).last == "SageMaker", "\(shown(composer))")
        let place = try #require(composer.engineState.candidates.firstIndex { $0.text == "SageMaker" })
        #expect(commits(composer.handleKeyDown(key(Character(String(place + 1))))) == ["SageMaker"])
        typeLetters("kuberne", composer)
        #expect(shown(composer).first == "Kubernetes", "rime-ice's: \(shown(composer))")
        _ = composer.handleKeyDown(enter)
        typeLetters("kubef", composer)
        #expect(shown(composer).dropFirst().first == "Kubeflow", "second: \(shown(composer))")
        _ = composer.handleKeyDown(enter)
        typeLetters("openrouter", composer)
        #expect(shown(composer).first == "OpenRouter")
        #expect(shown(composer).filter { $0.lowercased() == "openrouter" }.count == 1)
        _ = composer.handleKeyDown(enter)
        typeLetters("nihao", composer)
        #expect(shown(composer).first == "你好")
        #expect(commits(composer.handleKeyDown(space)) == ["你好"])
    }
}

private func unmodeledRules(_ schema: String) -> [String] {
    let rules = FuzzyPinyin.algebra(ofSchema: schema)
    let derived = Pinyin.algebra.map { "derive/\($0.pattern)/\($0.template)/" }
    let others = Pinyin.erased.sorted().map { "erase/^\($0)$/" } + Pinyin.abbreviations.map { "abbrev/\($0.pattern)/\($0.template)/" }
    let modeled = Set(derived + others)
    var out = rules.filter { !modeled.contains($0) }
    out += others.filter { !rules.contains($0) }.map { "lacks " + $0 }
    if rules.filter({ $0.hasPrefix("derive/") }) != derived { out.append("derive/ rules other than Pinyin.algebra's, in its order") }
    return out
}

private func englishDictionary() throws -> EnglishDictionary {
    _ = try RimeFixture.startup.get()
    return try #require(RimeService.shared.englishDictionary(waitingUpTo: 30))
}

private func shown(_ composer: Composer) -> [String] { composer.engineState.candidates.map(\.text) }

private func typeLetters(_ letters: String, _ composer: Composer) {
    for ch in letters { _ = composer.handleKeyDown(key(ch)) }
}

private func commits(_ response: Composer.Response) -> [String] {
    response.effects.compactMap { if case let .commit(text) = $0 { return text } else { return nil } }
}
