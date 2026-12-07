import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance contract for the Mac's Text Replacements as candidates (issue #249, owner-approved
// 2026-12-04), written from the issue's text only. Implementers do not edit Acceptance tests.
// The API the issue names: `SessionServices.textReplacements: () -> [String: String]` (shortcut to phrase; `{ [:] }` by
// default; the Mac's shell reads NSSpellChecker's userReplacementsDictionary) and `Config.textReplacements: Bool` (the
// JSON key "textReplacements", on by default, written only when off). Everything else is seen as the user sees it: the
// candidate panel's rows, what goes into the field, what is learned.
// Every shortcut and phrase here is made up ("xyz" → "Example phrase"); nothing is sent anywhere.

/// Made-up Text Replacements.
private enum Fake {
    static let shortcut = "xyz"
    static let phrase = "Example phrase"
    static let other = "Another example"
    /// A phrase of two lines (Text Replacements may have them).
    static let lines = "Example phrase\nsecond line"
}

/// librime as these tests need it: FakeEngine's candidates for the codes it knows (with `words`; a scheme's own once it
/// is selected: `schemes`); for letters it doesn't know, none at all with `bare` (as librime has none for keys that
/// spell no word), else the letters as typed (FakeEngine's). What it committed and which of its candidates were picked
/// are kept: what librime learns from (a candidate's frequency).
private final class ReplacementsEngine: PinyinEngine {
    let base = FakeEngine()
    private let bare: Bool
    private let full: [String: [String]]
    private let schemes: [String: [String: [String]]]
    private(set) var schemas: [String] = []
    private(set) var committed: [String] = []
    private(set) var picked: [Int] = []

    init(bare: Bool = false, words: [String: [String]] = [:], schemes: [String: [String: [String]]] = [:]) {
        self.bare = bare
        self.schemes = schemes
        base.dictionary.merge(words) { $1 }
        full = base.dictionary
    }

    /// Composing, with no candidate of its own.
    private var empty: Bool {
        bare && !base.input.isEmpty && base.dictionary[base.input] == nil && base.menu().words == [base.input]
    }

    func selectSchema(_ id: String) -> Bool {
        schemas.append(id)
        base.dictionary = schemes[id] ?? full
        return true
    }

    func processKey(_ keycode: Int32, mask: Int32) -> Bool {
        if !base.input.isEmpty, keycode == RimeKey.space || (0x31...0x39).contains(keycode) {
            if empty { return true }  // nothing to pick
            picked.append(keycode == RimeKey.space ? base.highlighted : Int(keycode - 0x31))
        }
        return base.processKey(keycode, mask: mask)
    }

    func takeCommit() -> String? {
        let text = base.takeCommit()
        if let text { committed.append(text) }
        return text
    }

    func snapshot() -> EngineSnapshot {
        guard empty else { return base.snapshot() }
        return EngineSnapshot(isComposing: true, preedit: base.input, cursor: base.input.count, candidates: [],
                              highlighted: 0, isAsciiMode: base.ascii)
    }

    func selectCandidate(onPage index: Int) -> Bool {
        picked.append(index)
        return empty ? false : base.selectCandidate(onPage: index)
    }

    func commitComposition() -> String? {
        let text: String?
        if empty {
            text = base.input
            base.clearComposition()
        } else {
            text = base.commitComposition()
        }
        if let text { committed.append(text) }
        return text
    }

    func deleteCandidate(onPage index: Int) -> Bool { base.deleteCandidate(onPage: index) }
    func setRemovedCandidates(_ texts: [String]) { base.setRemovedCandidates(texts) }
    var rawInput: String { base.rawInput }
    func clearComposition() { base.clearComposition() }
    func setAsciiMode(_ on: Bool) { base.setAsciiMode(on) }
}

/// A text field typing Chinese (the shell's part played as AutoLanguageRig plays it): the Mac's Text Replacements as
/// the shell reads them (`World.replacements`, read `World.reads` times), the English words learned
/// (`World.wordsLearned`) and what the session learns on the device (`learned`, kept in a file of its own).
private final class ReplacementsRig {
    final class World: @unchecked Sendable {
        var config: Config
        var replacements: [String: String]
        var reads = 0
        var wordsLearned: [String] = []

        init(_ config: Config, _ replacements: [String: String]) {
            self.config = config
            self.replacements = replacements
        }
    }

    let world: World
    let engine: ReplacementsEngine
    let host: FakeHost
    let learned: LearnedStore
    private let folder: URL

    /// `englishDictionary`: rime-ice's English dictionary (nil: none, no English words among the candidates).
    init(_ replacements: [String: String], engine: ReplacementsEngine = ReplacementsEngine(),
         englishDictionary: [String]? = nil, settings: (inout Config) -> Void = { _ in }) {
        var config = Config.default
        config.uiLanguage = "en"
        config.setOrder([Language.chinese, .english])
        settings(&config)
        let world = World(config, replacements)
        self.world = world
        self.engine = engine
        var services = SessionServices(loadSettings: { world.config })
        services.levelOne = { .engine(engine) }
        services.textReplacements = {
            world.reads += 1
            return world.replacements
        }
        let dictionary = englishDictionary.map { EnglishDictionary($0) }
        services.englishDictionary = { dictionary }
        services.learnEnglishWord = { world.wordsLearned.append($0) }
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("text-replacements-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        learned = LearnedStore(file: folder.appendingPathComponent("learned.json"), autocomplete: services.autocomplete,
                               temperature: TemperatureSupport(file: nil))
        services.learned = learned
        host = FakeHost(services: services)
        host.focus()
    }

    deinit { try? FileManager.default.removeItem(at: folder) }

    /// The candidate panel's rows as shown.
    var rows: [String] { host.panel?.rows.map(\.text) ?? [] }

    /// Types `keys`: the rows then.
    @discardableResult
    func type(_ keys: String) -> [String] {
        host.type(keys)
        return rows
    }

    /// The rows for `keys` today: the same field, with no Text Replacements on the Mac.
    static func today(_ keys: String, engine: ReplacementsEngine = ReplacementsEngine(),
                      englishDictionary: [String]? = nil, settings: (inout Config) -> Void = { _ in }) -> [String] {
        ReplacementsRig([:], engine: engine, englishDictionary: englishDictionary, settings: settings).type(keys)
    }
}

@Suite("Text Replacements", .serialized)
struct TextReplacementsAcceptanceTests {
    // MARK: What matches

    @Test func aShortcutMatchesOnceTheLettersTypedAreAllOfIt() {
        let rig = ReplacementsRig(["q": "Example q", "wo": Fake.phrase])
        // A one-letter shortcut: at the first key.
        #expect(rig.type("q") == ["q", "Example q"])
        rig.host.press(FakeHost.escape)
        // A shortcut's first letters aren't it; all of them are; one more letter isn't.
        #expect(!rig.type("w").contains(Fake.phrase), "\(rig.rows)")
        #expect(rig.type("o") == ["我", Fake.phrase, "窝"])
        #expect(!rig.type("x").contains(Fake.phrase), "\(rig.rows)")
    }

    @Test func caseDoesNotMatterOnEitherSide() {
        let rig = ReplacementsRig(["WO": "Example upper", "XyZ": "Example mixed"])
        #expect(rig.type("wo") == ["我", "Example upper", "窝"])
        rig.host.press(FakeHost.escape)
        #expect(rig.type("xyz") == ["xyz", "Example mixed"])
    }

    @Test func ofShortcutsTheSameButForCaseOneIsOfferedOnceTheExactOneFirst() {
        let exact = ReplacementsRig(["Wo": "Example capital", "wo": "Example lower", "WO": "Example upper"])
        #expect(exact.type("wo") == ["我", "Example lower", "窝"])
        let either = ReplacementsRig(["Wo": "Example capital", "WO": "Example upper"])
        let rows = either.type("wo")
        #expect(rows.count == 3 && rows.first == "我" && rows.last == "窝", "\(rows)")
        #expect(["Example capital", "Example upper"].contains(rows.dropFirst().first ?? ""), "\(rows)")
    }

    // MARK: Where it goes

    @Test func withCandidatesOfItsOwnItIsSecondAndTheFirstStaysChosen() throws {
        let rig = ReplacementsRig(["wo": Fake.phrase])
        #expect(rig.type("wo") == ["我", Fake.phrase, "窝"])
        let panel = try #require(rig.host.panel)
        #expect(panel.highlighted == 0)
        #expect(panel.rows.map(\.label) == ["1", "2", "3"])
    }

    @Test func withNoCandidatesOfItsOwnItIsFirstAndChosen() {
        #expect(ReplacementsRig.today(Fake.shortcut, engine: ReplacementsEngine(bare: true)).isEmpty,
                "librime has none for these letters")
        let rig = ReplacementsRig([Fake.shortcut: Fake.phrase], engine: ReplacementsEngine(bare: true))
        #expect(rig.type(Fake.shortcut) == [Fake.phrase])
        #expect(rig.host.panel?.highlighted == 0)
    }

    // MARK: Picking it

    @Test func aDigitPutsInTheWholePhraseItsLinesKept() {
        let rig = ReplacementsRig(["wo": Fake.lines])
        let rows = rig.type("wo")
        #expect(rows.count == 3 && rows.first == "我" && rows.last == "窝", "\(rows)")
        #expect(rows.dropFirst().first?.contains("Example phrase") == true, "\(rows)")
        rig.host.type("2")
        #expect(rig.host.document == Fake.lines)
        #expect(rig.engine.rawInput.isEmpty && rig.host.marked.isEmpty, "the composition is cleared")
        #expect(rig.rows.isEmpty, "\(rig.rows)")
        // The candidate after it is picked by the next digit.
        rig.type("wo")
        rig.host.type("3")
        #expect(rig.host.document == Fake.lines + "窝")
    }

    @Test func withNoCandidatesOfItsOwnTheDigitOnePutsItIn() {
        let rig = ReplacementsRig([Fake.shortcut: Fake.lines], engine: ReplacementsEngine(bare: true))
        rig.type(Fake.shortcut)
        rig.host.type("1")
        #expect(rig.host.document == Fake.lines)
        #expect(rig.engine.rawInput.isEmpty && rig.rows.isEmpty, "\(rig.rows)")
    }

    @Test(arguments: ["Return", "Tab"])
    func theKeyThatInsertsPutsItInWhenItIsChosen(_ key: String) {
        let rig = ReplacementsRig(["wo": Fake.lines]) { $0.candidateLayout = .vertical }
        rig.type("wo")
        rig.host.press(FakeHost.down)
        #expect(rig.host.panel?.highlighted == 1)
        rig.host.press(key == "Return" ? FakeHost.enter : FakeHost.tab)
        #expect(rig.host.document == Fake.lines)
        #expect(rig.engine.rawInput.isEmpty)
    }

    @Test func aClickOnItPutsItIn() {
        let rig = ReplacementsRig(["wo": Fake.lines])
        rig.type("wo")
        rig.host.send(.pick(1))
        #expect(rig.host.document == Fake.lines)
        #expect(rig.engine.rawInput.isEmpty)
    }

    @Test func spaceStillPicksTheFirstCandidate() {
        let rig = ReplacementsRig(["wo": Fake.phrase])
        #expect(rig.type("wo") == ["我", Fake.phrase, "窝"])
        rig.host.press(FakeHost.space)
        #expect(rig.host.document == "我")
    }

    @Test(arguments: [" ", ","])
    func nothingIsReplacedByItself(_ key: String) {
        let before = ReplacementsRig([:])
        before.type("wo" + key)
        let rig = ReplacementsRig(["wo": Fake.phrase])
        #expect(rig.type("wo").contains(Fake.phrase), "\(rig.rows)")
        rig.type(key)
        #expect(rig.host.document == before.host.document)
        #expect(!rig.host.document.contains(Fake.phrase))
    }

    @Test func pickingItLearnsNothing() throws {
        let rig = ReplacementsRig([Fake.shortcut: Fake.phrase], englishDictionary: [])
        let items = rig.learned.items(appName: { _ in nil })
        let picks = rig.learned.picks
        // Twice: letters put in as typed are learned the second time.
        for _ in 0..<2 {
            #expect(rig.type(Fake.shortcut) == ["xyz", Fake.phrase])
            rig.host.type("2")
        }
        #expect(rig.host.document == Fake.phrase + Fake.phrase)
        #expect(rig.world.wordsLearned.isEmpty, "\(rig.world.wordsLearned)")
        // librime was given no pick and committed nothing: no frequency changed.
        #expect(rig.engine.picked.isEmpty && rig.engine.committed.isEmpty,
                "\(rig.engine.picked) \(rig.engine.committed)")
        #expect(rig.learned.items(appName: { _ in nil }) == items)
        #expect(rig.learned.picks == picks)
        #expect(rig.learned.flush())
        let file = try #require(rig.learned.file)
        let kept = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        #expect(!kept.contains(Fake.phrase) && !kept.contains(Fake.shortcut))
    }

    // MARK: What isn't offered

    @Test func aShortcutWithAnythingButLettersIsNotOffered() {
        let rig = ReplacementsRig(["w.o": "Example dotted", "w o": "Example spaced", "w-o": "Example dashed",
                                   "wo1": "Example digit", "": "Example empty", Fake.shortcut: Fake.phrase])
        #expect(rig.type("wo") == ["我", "窝"])
        rig.host.press(FakeHost.escape)
        #expect(rig.type(Fake.shortcut) == ["xyz", Fake.phrase], "a shortcut of letters beside them still is")
    }

    @Test func aPhraseThatIsEmptyTheShortcutItselfOrTooLongIsNotOffered() {
        let tooLong = String(repeating: "e", count: Composer.maxNoteLength + 1)
        let rig = ReplacementsRig(["wo": "", "nihao": "nihao", "jintian": tooLong, Fake.shortcut: Fake.phrase])
        #expect(rig.type("wo") == ["我", "窝"])
        rig.host.press(FakeHost.escape)
        #expect(rig.type("nihao") == ["你好", "拟好"])
        rig.host.press(FakeHost.escape)
        #expect(rig.type("jintian") == ["今天", "金天"])
        rig.host.press(FakeHost.escape)
        #expect(rig.type(Fake.shortcut) == ["xyz", Fake.phrase], "a phrase beside them still is")
    }

    @Test func aPhraseAsLongAsANoteIsOffered() {
        let longest = String(repeating: "e", count: Composer.maxNoteLength)
        let rig = ReplacementsRig([Fake.shortcut: longest])
        #expect(rig.type(Fake.shortcut).count == 2, "\(rig.rows.count) rows")
        rig.host.type("2")
        #expect(rig.host.document == longest)
    }

    // MARK: Off, or nothing on the Mac

    @Test func turnedOffTheCandidatesAndDigitsAreTodays() {
        let on = ReplacementsRig(["wo": Fake.phrase])
        #expect(on.type("wo") == ["我", Fake.phrase, "窝"])
        let off = ReplacementsRig(["wo": Fake.phrase]) { $0.textReplacements = false }
        #expect(off.type("wo") == ["我", "窝"])
        off.host.type("2")
        #expect(off.host.document == "窝")
    }

    @Test func withNothingOnTheMacOrNoMatchTheCandidatesAndDigitsAreTodays() {
        let control = ReplacementsRig(["wo": Fake.phrase])
        #expect(control.type("wo") == ["我", Fake.phrase, "窝"])
        let lists: [[String: String]] = [[:], [Fake.shortcut: Fake.phrase, "wox": Fake.other, "won": "Example won"]]
        for replacements in lists {
            let rig = ReplacementsRig(replacements)
            #expect(rig.type("wo") == ["我", "窝"], "\(replacements)")
            rig.host.type("2")
            #expect(rig.host.document == "窝", "\(replacements)")
        }
    }

    // MARK: Reading the Mac's list

    @Test func theListIsReadOnceWhenACompositionStarts() {
        let rig = ReplacementsRig([Fake.shortcut: Fake.phrase])
        let before = rig.world.reads
        rig.type("xy")
        rig.host.press(backspaceKey)
        rig.type("yz")
        #expect(rig.rows == ["xyz", Fake.phrase])
        #expect(rig.world.reads - before == 1, "read \(rig.world.reads - before) times in one composition")
        rig.host.press(FakeHost.escape)
        rig.type("wo")
        #expect(rig.world.reads - before == 2, "read \(rig.world.reads - before) times in two compositions")
    }

    @Test func aChangedListShowsFromTheNextComposition() {
        let rig = ReplacementsRig([Fake.shortcut: Fake.phrase])
        #expect(rig.type(Fake.shortcut) == ["xyz", Fake.phrase])
        // Changed in System Settings while this composition goes on: it was read when it started.
        rig.world.replacements = [Fake.shortcut: Fake.other]
        rig.host.press(backspaceKey)
        #expect(rig.type("z") == ["xyz", Fake.phrase])
        rig.host.press(FakeHost.escape)
        // The next composition has it, no restart.
        #expect(rig.type(Fake.shortcut) == ["xyz", Fake.other])
        rig.host.press(FakeHost.escape)
        // Removed there: gone from the next one.
        rig.world.replacements = [:]
        #expect(rig.type(Fake.shortcut) == ReplacementsRig.today(Fake.shortcut))
    }

    // MARK: English words among the candidates

    /// A word learned ("Exampleword") completes the letters typed; librime has nothing of its own for them.
    @Test func amongEnglishWordsItIsSecondAfterTheWordThatCompletesTheLetters() throws {
        let words: (inout Config) -> Void = { $0.englishWords = ["Exampleword"] }
        let today = ReplacementsRig.today("exampl", engine: ReplacementsEngine(bare: true), englishDictionary: [],
                                          settings: words)
        try #require(today.first == "Exampleword", "the word completes the letters: \(today)")
        let rig = ReplacementsRig(["exampl": Fake.phrase], engine: ReplacementsEngine(bare: true),
                                  englishDictionary: [], settings: words)
        #expect(rig.type("exampl") == [today[0], Fake.phrase] + today.dropFirst())
        #expect(rig.host.panel?.highlighted == 0)
        rig.host.type("2")
        #expect(rig.host.document == Fake.phrase)
    }

    @Test func amongEnglishWordsItIsFirstWithNoWordToComplete() {
        let words: (inout Config) -> Void = { $0.englishWords = ["Exampleword"] }
        #expect(ReplacementsRig.today("xyzzy", engine: ReplacementsEngine(bare: true), englishDictionary: [],
                                       settings: words).isEmpty)
        let rig = ReplacementsRig(["xyzzy": Fake.phrase], engine: ReplacementsEngine(bare: true),
                                  englishDictionary: [], settings: words)
        #expect(rig.type("xyzzy") == [Fake.phrase])
        rig.host.type("1")
        #expect(rig.host.document == Fake.phrase)
    }

    /// rime-ice's English dictionary (as AutoLanguageRig gives it): letters that are an English word and no pinyin have
    /// the word among their candidates, with a Chinese partial match, as librime lays them out
    /// (AutoLanguageAcceptanceTests).
    @Test func amongTheCandidatesOfAnEnglishWordItIsSecond() throws {
        let words = ["github": ["个体", "github"]]
        let dictionary = ["github", "hello"]
        let today = ReplacementsRig.today("github", engine: ReplacementsEngine(words: words),
                                          englishDictionary: dictionary)
        try #require(today.contains("github") && today.count > 1, "\(today)")
        let rig = ReplacementsRig(["github": Fake.phrase], engine: ReplacementsEngine(words: words),
                                  englishDictionary: dictionary)
        #expect(rig.type("github") == [today[0], Fake.phrase] + today.dropFirst())
        rig.host.type("2")
        #expect(rig.host.document == Fake.phrase)
    }

    // MARK: Every way of typing Chinese

    /// The scheme, keys that are a code of it, and its candidates for them.
    static let schemes: [(String, String, [String])] = [
        ("double_pinyin_flypy", "nihc", ["你好", "拟好"]),
        ("wubi86", "wqvb", ["你好", "您好"]),
        ("bopomofo", "su", ["你", "妳"]),
    ]

    @Test(arguments: schemes)
    func everyWayOfTypingChineseOffersItTheSameWay(_ scheme: String, _ keys: String, _ candidates: [String]) {
        let engine = ReplacementsEngine(bare: true, schemes: [scheme: [keys: candidates]])
        let rig = ReplacementsRig([keys: Fake.phrase, Fake.shortcut: Fake.other], engine: engine) {
            $0.pinyinScheme = scheme
        }
        #expect(rig.type(keys) == [candidates[0], Fake.phrase] + candidates.dropFirst())
        #expect(engine.schemas.last == scheme)
        rig.host.send(.pick(1))
        #expect(rig.host.document == Fake.phrase)
        // Keys that are no code: none of its own, the replacement first.
        #expect(rig.type(Fake.shortcut) == [Fake.other])
        rig.host.send(.pick(0))
        #expect(rig.host.document == Fake.phrase + Fake.other)
        #expect(engine.picked.isEmpty && engine.committed.isEmpty, "\(engine.picked) \(engine.committed)")
    }

    // MARK: The setting

    /// What `JSONEncoder` wrote of the setting (nil: nothing).
    private struct Saved: Decodable {
        var textReplacements: Bool?
    }

    private func saved(_ config: Config) throws -> Saved {
        try JSONDecoder().decode(Saved.self, from: JSONEncoder().encode(config))
    }

    @Test func onByDefaultAndReadFromTheFile() throws {
        #expect(Config.default.textReplacements)
        let old = try JSONDecoder().decode(Config.self, from: Data(#"{"inputLanguages":["zh","en"]}"#.utf8))
        #expect(old.textReplacements, "a file from before the setting: on")
        let on = try JSONDecoder().decode(Config.self,
                                          from: Data(#"{"inputLanguages":["zh","en"],"textReplacements":true}"#.utf8))
        #expect(on.textReplacements)
        let off = try JSONDecoder().decode(Config.self,
                                           from: Data(#"{"inputLanguages":["zh","en"],"textReplacements":false}"#.utf8))
        #expect(!off.textReplacements)
        #expect(Config.allKeys.contains("textReplacements"))
    }

    @Test func writtenOnlyWhenOffAndKeptOff() throws {
        #expect(try saved(.default).textReplacements == nil, "on, the default: not written")
        var config = Config.default
        config.textReplacements = false
        #expect(try saved(config).textReplacements == false)
        let reloaded = try JSONDecoder().decode(Config.self, from: JSONEncoder().encode(config))
        #expect(!reloaded.textReplacements)
        config.textReplacements = true
        #expect(try saved(config).textReplacements == nil, "back on: not written")
    }
}
