import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Independent acceptance contract for 速成 (Quick, Simplified Cangjie) as a way of typing (issue #234, owner approved
// 2026-12-04), written from the spec's text by a separate agent; the implementer doesn't edit it (AGENTS.md rule 11).
// It is added exactly the way Wubi 86 is (WubiTests.swift; AGENTS.md rule 1).
//
// The spec's interface: PinyinScheme gains `case quick = "quick5"` (rime-quick's schema id), so
// PinyinScheme(setting: "quick5") is `.quick`, Config.pinyinScheme stores "quick5" and `Config.typedPinyin.schema` is
// "quick5"; PinyinScheme.allCases and `others` list it; it is no Shuangpin scheme and `isPinyin` is false (no fuzzy
// pinyin, personal dictionaries, English words or shape codes). TypingWay gains `.quick`
// (`TypingWay(PinyinScheme.quick)`, `scheme(shuangpin:)` → `.quick`). Its name is tr("速成", "Quick (Sucheng)") for both
// (`name(in:)`), in the existing "pinyinScheme" settings field, whose help has an example (你: `of`).
// Assumed beyond the spec's words (as Wubi's were): TypingWay.quick's raw value is "quick" (a plain `case quick`) and it
// comes after the four ways there were, which keep their order; its Rime patch is `quick5.custom.yaml` in the Rime user
// folder, written by the existing writers (FuzzyPinyin.apply, PersonalDictionaryStore.importDictionary, given
// `scheme: .quick`) from `quick5.schema.yaml` beside rime-ice's, as Wubi's `wubi86.custom.yaml` is; its lines are written
// as Wubi's are, a key path and its value on a line (`reverse_lookup/dictionary: rime_ice`, `speller/delimiter: " '"`,
// `speller/auto_select: false`, `Shift_L: commit_text`), and its characters as the spec gives them
// (`switches/@<index of "simplification">/reset: 1`, `simplifier/opencc_config: t2s.json | t2tw.json | t2hk.json`, and
// the Traditional quotation marks 「」『』 as for other Traditional output). PinyinScheme.applySchemaList(.quick, userDir:)
// lists the schema. The characters: picking 速成 with none ever chosen chooses Hong Kong's (`setPinyinScheme`, as Zhuyin
// chooses Taiwan's); characters chosen are kept. No new settings field, command or shortcut.
//
// Not seen here: the real librime (Tests/AllInOneIMERimeTests/Acceptance/QuickRimeTests.swift), the caret
// (QuickCaretAcceptanceTests), and the Mac's settings search words (quick sucheng jianyi … 速成 簡易 简易: the Mac test
// target, which this agent was not asked to write in).

/// A stand-in for librime: 速成 codes (as librime 1.16.1 gave them on rime-quick @207d1ef with rime-cangjie's
/// cangjie5.base.dict.yaml @fcb3d7d, in Hong Kong's characters, cut short) while "quick5" is selected, full pinyin
/// otherwise.
private final class QuickEngine: PinyinEngine {
    let base = FakeEngine()
    private(set) var selected: [String] = []

    static let quick = [
        "a": ["日", "曰"], "ab": ["明", "閒", "晴", "日月", "晞"], "of": ["你", "無", "係", "焦", "偽"],
        "hi": ["的", "我", "等", "得", "風"], "x": ["的"], "z": ["我"], "ofhi": ["你的", "你得", "你我", "無私", "無風"],
    ]

    init() { base.dictionary = ["nihao": ["你好", "拟好"]] }

    func selectSchema(_ id: String) -> Bool {
        selected.append(id)
        base.dictionary = id == "quick5" ? Self.quick : ["nihao": ["你好", "拟好"]]
        return true
    }

    func processKey(_ keycode: Int32, mask: Int32) -> Bool { base.processKey(keycode, mask: mask) }
    func takeCommit() -> String? { base.takeCommit() }
    func snapshot() -> EngineSnapshot { base.snapshot() }
    func selectCandidate(onPage index: Int) -> Bool { base.selectCandidate(onPage: index) }
    func deleteCandidate(onPage index: Int) -> Bool { base.deleteCandidate(onPage: index) }
    func setRemovedCandidates(_ texts: [String]) { base.setRemovedCandidates(texts) }
    func commitComposition() -> String? { base.commitComposition() }
    var rawInput: String { base.rawInput }
    func clearComposition() { base.clearComposition() }
    func setAsciiMode(_ on: Bool) { base.setAsciiMode(on) }
}

@Suite("Quick (Sucheng)", .serialized)
struct QuickTests {
    /// rime-quick's quick5.schema.yaml at the commit the spec pins (207d1efcc0dc9574510b61be861544edcf993736, sha256
    /// f890706c…), as the Rime shared folder has it beside rime-ice's.
    static let quickSchema = """
        # Rime schema settings
        # encoding: utf-8

        schema:
          schema_id: quick5
          name: 速成
          version: "0.20"
          author:
            - 佛振 <chen.sst@gmail.com>
          description: |
            速成、倉頡詞句連打
            碼表源自倉頡之友發佈的《五倉世紀版》
            www.chinesecj.com
          dependencies:
            - luna_quanpin

        switches:
          - name: ascii_mode
            reset: 0
            states: [ 中文, 西文 ]
            abbrev: [ 中, Ａ ]
          - name: full_shape
            states: [ 半角, 全角 ]
          - name: simplification
            states: [ 漢字, 汉字 ]
          - name: ascii_punct
            states: [ 。，, ．， ]

        engine:
          processors:
            - ascii_composer
            - recognizer
            - key_binder
            - speller
            - punctuator
            - selector
            - navigator
            - express_editor
          segmentors:
            - ascii_segmentor
            - matcher
            - abc_segmentor
            - punct_segmentor
            - fallback_segmentor
          translators:
            - punct_translator
            - script_translator
            - reverse_lookup_translator
          filters:
            - simplifier
            - uniquifier

        speller:
          alphabet: zyxwvutsrqponmlkjihgfedcba
          delimiter: " ;'"
          algebra:
            - 'derive/^([^z])\\w+(\\w)$/$1$2/'  # 取倉頡首尾二碼爲速成碼

        translator:
          dictionary: quick5
          prism: quick5
          preedit_format:
            - "xlit|abcdefghijklmnopqrstuvwxyz;'|日月金木水火土竹戈十大中一弓人心手口尸廿山女田難卜符··|"
          comment_format:
            - "xlit|abcdefghijklmnopqrstuvwxyz~|日月金木水火土竹戈十大中一弓人心手口尸廿山女田難卜符～|"
          disable_user_dict_for_patterns:
            - "^z.*$"
            - "^yyy.*$"

        abc_segmentor:
          extra_tags:
            - reverse_lookup

        reverse_lookup:
          dictionary: luna_pinyin
          prism: luna_quanpin
          prefix: "`"
          suffix: "'"
          tips: 〔拼音〕
          preedit_format:
            - xform/([nl])v/$1ü/
            - xform/([nl])ue/$1üe/
            - xform/([jqxy])v/$1u/
          comment_format:
            - 'xform/( |^)([^z][a-z]+)(?=$| )/\\1\\2〔\\U\\2\\E〕/'
            - 'xform/( |^)([^z])\\w+(\\w)(?=〔|$)/\\1\\2\\3/'
            - "xlit|abcdefghijklmnopqrstuvwxyz~|日月金木水火土竹戈十大中一弓人心手口尸廿山女田難卜符～|"
            - "xlit|ABCDEFGHIJKLMNOPQRSTUVWXYZ|日月金木水火土竹戈十大中一弓人心手口尸廿山女田難卜符|"
            - 'xform/ /、/'

        punctuator:
          import_preset: default

        key_binder:
          import_preset: default

        recognizer:
          import_preset: default
          patterns:
            reverse_lookup: "`[a-z]*'?$"

        __patch:
          # 使用八股文語言模型
          - grammar:/hant?
          # 用家自選配置
          - quick5.custom:/patch?

        """

    /// A small rime-ice schema: its Traditional switch, spelling rules (fuzzy pinyin's patch needs some), its dictionary.
    static let iceSchema = """
        schema:
          schema_id: rime_ice
        switches:
          - name: ascii_mode
            states: [ 中, Ａ ]
          - name: traditionalization
            states: [ 简, 繁 ]
        speller:
          alphabet: abcdefghijklmnopqrstuvwxyz
          algebra:
            - derive/^([nl])ue$/$1ve/
        translator:
          dictionary: rime_ice
        traditionalize:
          option_name: traditionalization
          opencc_config: s2t.json

        """

    private func service(language: String = "en", characters: String? = nil,
                         scheme: String? = nil) throws -> (SettingsService, URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("quick-settings-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("config.json")
        var json: [String: Any] = ["inputLanguages": ["zh", "en"], "uiLanguage": language]
        if let characters { json["chineseCharacters"] = characters }
        if let scheme { json["pinyinScheme"] = scheme }
        try JSONSerialization.data(withJSONObject: json).write(to: url)
        let library = PluginLibrary(directory: folder.appendingPathComponent("plugins"))
        return (SettingsService(store: SettingsStore(configURL: url), platform: .mac, library: library), url)
    }

    private func remove(_ url: URL) { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    /// The Rime folders as the Mac has them: the shared one (rime-ice's schema and dictionary, Quick's schema, the app's
    /// filter of the candidates removed in its `lua/`) and the user's. `quickSchema` is the schema written there.
    private func rimeFolders(quickSchema: String = QuickTests.quickSchema) throws -> (root: URL, schema: URL, user: URL) {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("quick-rime-\(UUID().uuidString)")
        let shared = root.appendingPathComponent("shared")
        let user = root.appendingPathComponent("user")
        try fm.createDirectory(at: shared.appendingPathComponent("lua"), withIntermediateDirectories: true)
        try fm.createDirectory(at: user, withIntermediateDirectories: true)
        let schema = shared.appendingPathComponent("rime_ice.schema.yaml")
        try Self.iceSchema.write(to: schema, atomically: true, encoding: .utf8)
        try "---\nname: rime_ice\nversion: \"1\"\nsort: by_weight\n...\n你好\tni hao\t1000\n"
            .write(to: shared.appendingPathComponent("rime_ice.dict.yaml"), atomically: true, encoding: .utf8)
        try quickSchema.write(to: shared.appendingPathComponent("quick5.schema.yaml"), atomically: true, encoding: .utf8)
        try "-- the app's filter of the candidates removed\n"
            .write(to: shared.appendingPathComponent("lua/\(RemovedCandidates.luaFilter).lua"), atomically: true, encoding: .utf8)
        return (root, schema, user)
    }

    private func level(_ config: @escaping () -> Config, engine: QuickEngine) -> FakeHost {
        var services = SessionServices(loadSettings: config)
        services.levelOne = { .engine(engine) }
        services.englishDictionary = { EnglishDictionary([]) }
        let host = FakeHost(services: services)
        host.focus()
        return host
    }

    // MARK: The choice

    @Test func quick5IsAWayOfItsOwnNeitherPinyinNorShuangpin() {
        let scheme = PinyinScheme(setting: "quick5")
        #expect(scheme == .quick)
        #expect(scheme.rawValue == "quick5")
        #expect(scheme.schema == "quick5")
        #expect(scheme.setting == "quick5")
        #expect(PinyinScheme.allCases.contains(.quick))
        #expect(PinyinScheme.others.contains(.quick))
        #expect(!scheme.isShuangpin)
        #expect(!scheme.isPinyin, "Quick's letters are no pinyin: no fuzzy pinyin, personal dictionaries, English words, shape codes")
        #expect(!PinyinScheme.shuangpin.contains(.quick))
        #expect(scheme != .wubi && scheme != .zhuyin && scheme != .full)
        #expect(scheme.schemaList == ["rime_ice", "quick5"], "full pinyin's first, then Quick's: \(scheme.schemaList)")
        // The ones before it still mean what they did; others stay full pinyin.
        #expect(PinyinScheme(setting: "wubi86") == .wubi && PinyinScheme(setting: "bopomofo") == .zhuyin)
        #expect(PinyinScheme(setting: nil) == .full && PinyinScheme(setting: "full") == .full)
        for unknown in ["quick", "cangjie5", "quick3"] {
            #expect(PinyinScheme(setting: unknown) == .full, "an unknown way stays full pinyin: \(unknown)")
        }
    }

    @Test func quickIsAWayInTheTypingPicker() {
        #expect(TypingWay.allCases.contains(.quick))
        #expect(TypingWay.quick.rawValue == "quick")
        #expect(Array(TypingWay.allCases.prefix(4)) == [.fullPinyin, .shuangpin, .zhuyin, .wubi], "the ways before it keep their order")
        #expect(TypingWay(PinyinScheme.quick) == .quick)
        #expect(TypingWay.quick.scheme(shuangpin: .xiaohe) == .quick)
        #expect(TypingWay.quick.scheme(shuangpin: .ziguang) == .quick)
        // Every scheme still has its way, Shuangpin exactly the Shuangpin schemes; every way has a scheme.
        for scheme in PinyinScheme.allCases {
            #expect((TypingWay(scheme) == .shuangpin) == scheme.isShuangpin, "\(scheme)")
        }
        #expect(Set(PinyinScheme.allCases.map { TypingWay($0) }) == Set(TypingWay.allCases))
        #expect(TypingWay(PinyinScheme.wubi) == .wubi && TypingWay(PinyinScheme.zhuyin) == .zhuyin)
    }

    @Test func theChoiceIsSavedAsQuick5() throws {
        var config = Config.default
        config.pinyinScheme = "quick5"
        let saved = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(config)) as? [String: Any])
        #expect(saved["pinyinScheme"] as? String == "quick5")
        let loaded = try JSONDecoder().decode(Config.self, from: JSONEncoder().encode(config))
        #expect(loaded.pinyinScheme == "quick5")
        #expect(loaded.typedPinyin == .quick)
        #expect(loaded.typedPinyin.schema == "quick5")
        let file = try JSONDecoder().decode(Config.self, from: Data(#"{"inputLanguages":["zh","en"],"pinyinScheme":"quick5"}"#.utf8))
        #expect(file.typedPinyin == .quick)
    }

    @Test func itsNameInChineseAndEnglish() {
        #expect(PinyinScheme.quick.name(in: "zh") == "速成")
        #expect(PinyinScheme.quick.name(in: "zh-Hans") == "速成")
        #expect(PinyinScheme.quick.name(in: "en") == "Quick (Sucheng)")
        #expect(TypingWay.quick.name(in: "zh") == "速成")
        #expect(TypingWay.quick.name(in: "zh-Hans") == "速成")
        #expect(TypingWay.quick.name(in: "en") == "Quick (Sucheng)")
    }

    @Test func settingsOffersQuickInTheTypingPickerInEveryLanguage() throws {
        let catalog = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/Localizable.xcstrings")
        let tables = try StringCatalog.tables(from: Data(contentsOf: catalog))
        for language in ["zh", "en", "fr", "de", "es", "ja", "ko"] {
            let (service, url) = try service(language: language)
            defer { remove(url) }
            let field = try #require(service.document().field("pinyinScheme"), "\(language)")
            let choice = try #require(field.choices?.first { $0.value == .string("quick5") }, "\(language)")
            #expect(!choice.label.isEmpty, "\(language)")
            if language == "zh" { #expect(choice.label == "速成") }
            if language == "en" { #expect(choice.label == "Quick (Sucheng)") }
            // Every other way is still offered beside it.
            #expect(field.choices?.contains { $0.value == .string("wubi86") } == true, "\(language)")
        }
        // Every language the catalog translates the other ways into has Quick's name too (`make strings`).
        let languages = tables.filter { $0.value["Full pinyin"]?.isEmpty == false }.map(\.key)
        #expect(!languages.isEmpty)
        for language in languages {
            #expect(tables[language]?["Quick (Sucheng)"]?.isEmpty == false, "\(language): Quick (Sucheng)")
        }
    }

    /// The help under the choice has an example for Quick as for the others (你: of), in Chinese and in English.
    @Test func theHelpHasAQuickExample() throws {
        for language in ["zh", "en"] {
            let (service, url) = try service(language: language)
            defer { remove(url) }
            let help = try #require(service.document().field("pinyinScheme")?.help, "\(language)")
            // "你: of" (or "你：of", "你: `of`"), as Wubi's is "王: gggg".
            #expect(help.range(of: #"你\s*[:：]\s*`?of\b"#, options: .regularExpression) != nil, "\(language): \(help)")
            let named = language == "zh" ? help.contains("速成") : help.contains("Quick") || help.contains("Sucheng")
            #expect(named, "\(language): \(help)")
        }
    }

    @Test func pickingQuickSavesItAndAddsNoSettingOfItsOwn() throws {
        let (service, url) = try service()
        defer { remove(url) }
        let before = Set(service.document().sections.flatMap(\.fields).map(\.id))
        _ = try service.set("pinyinScheme", to: .string("quick5")).get()
        #expect(try Config.load(from: url).pinyinScheme == "quick5")
        #expect(service.document().field("pinyinScheme")?.value == .string("quick5"))
        let (quick, quickURL) = try self.service(scheme: "quick5")
        defer { remove(quickURL) }
        let after = Set(quick.document().sections.flatMap(\.fields).map(\.id))
        #expect(after.isSubset(of: before), "new fields with Quick: \(after.subtracting(before))")
        // Shape codes are for pinyin: not shown with Quick, as with Wubi and Zhuyin.
        #expect(before.contains("shapeCode"))
        #expect(quick.document().field("shapeCode") == nil)
    }

    // MARK: The characters

    /// Quick's dictionary is in Traditional characters: picked by one who never chose characters, it chooses Hong Kong's,
    /// as Zhuyin chooses Taiwan's; whichever way it is picked (the settings field, the typing way, the scheme).
    @Test func pickingQuickWithNoCharactersChosenChoosesHongKong() throws {
        let (service, url) = try service()
        defer { remove(url) }
        _ = try service.set("pinyinScheme", to: .string("quick5")).get()
        #expect(try Config.load(from: url).chineseCharacters == .hongkong)

        let (_, wayURL) = try self.service()
        defer { remove(wayURL) }
        let byWay = SettingsStore(configURL: wayURL)
        byWay.setTypingWay(.quick)
        #expect(byWay.config.chineseCharacters == .hongkong)
        #expect(try Config.load(from: wayURL).chineseCharacters == .hongkong)
        #expect(try Config.load(from: wayURL).pinyinScheme == "quick5")

        let (_, schemeURL) = try self.service()
        defer { remove(schemeURL) }
        SettingsStore(configURL: schemeURL).setPinyinScheme(.quick)
        #expect(try Config.load(from: schemeURL).chineseCharacters == .hongkong)
    }

    /// Characters chosen are followed: Taiwan's, Hong Kong's, and Simplified (converted from Quick's Traditional).
    @Test(arguments: ["taiwan", "hongkong", "simplified"])
    func pickingQuickKeepsTheCharactersChosen(_ characters: String) throws {
        let (service, url) = try service(characters: characters)
        defer { remove(url) }
        _ = try service.set("pinyinScheme", to: .string("quick5")).get()
        let saved = try Config.load(from: url)
        #expect(saved.pinyinScheme == "quick5")
        #expect(saved.chineseCharacters == ChineseCharacters(rawValue: characters), "\(characters) kept: \(String(describing: saved.chineseCharacters))")
        let (_, wayURL) = try self.service(characters: characters)
        defer { remove(wayURL) }
        SettingsStore(configURL: wayURL).setTypingWay(.quick)
        #expect(try Config.load(from: wayURL).chineseCharacters == ChineseCharacters(rawValue: characters))
    }

    /// The other ways' rule is as it was: Zhuyin chooses Taiwan's for one who never chose, Wubi and the rest none.
    @Test func theOtherWaysCharactersAreAsBefore() throws {
        let (_, zhuyin) = try service()
        defer { remove(zhuyin) }
        SettingsStore(configURL: zhuyin).setTypingWay(.zhuyin)
        #expect(try Config.load(from: zhuyin).chineseCharacters == .taiwan)
        let (_, others) = try service()
        defer { remove(others) }
        let store = SettingsStore(configURL: others)
        store.setTypingWay(.wubi)
        store.setTypingWay(.shuangpin)
        store.setTypingWay(.fullPinyin)
        #expect(try Config.load(from: others).chineseCharacters == nil)
    }

    // MARK: The typing picker's memory

    @Test func quickChosenAsAWaySavesQuick5AndTheShuangpinSchemeComesBack() throws {
        let (_, url) = try service()
        defer { remove(url) }
        let store = SettingsStore(configURL: url)
        store.setPinyinScheme(.ziranma)
        store.setTypingWay(.quick)
        #expect(store.typingWay == .quick)
        #expect(store.config.typedPinyin == .quick)
        #expect(try Config.load(from: url).pinyinScheme == "quick5")
        #expect(store.shuangpinScheme == .ziranma, "Quick between doesn't forget the Shuangpin scheme")
        store.setTypingWay(.shuangpin)
        #expect(try Config.load(from: url).pinyinScheme == "double_pinyin")
        store.setTypingWay(.quick)
        store.setTypingWay(.fullPinyin)
        #expect(store.config.pinyinScheme == nil && store.typingWay == .fullPinyin)
        // The way shown follows the config.
        store.config.pinyinScheme = "quick5"
        #expect(store.typingWay == .quick)
        let (_, savedURL) = try service(scheme: "quick5")
        defer { remove(savedURL) }
        #expect(SettingsStore(configURL: savedURL).typingWay == .quick)
        #expect(SettingsStore(configURL: savedURL).shuangpinScheme == .xiaohe)
    }

    // MARK: Typing

    @Test func nextKeyTypesQuickInThePanelAsEveryWayDoes() throws {
        final class Box { var config = Config.default }
        let box = Box()
        box.config.setOrder([Language.chinese, .english])
        let engine = QuickEngine()
        let host = level({ box.config }, engine: engine)
        host.type("nihao")
        host.press(FakeHost.space)
        #expect(host.document == "你好")

        // Picked in Settings: the next key types Quick, without leaving the field.
        box.config.pinyinScheme = "quick5"
        host.type("of")
        #expect(engine.selected.last == "quick5")
        #expect(engine.rawInput == "of")
        // Only in the panel (its input line, in the Latin letters typed), the first row chosen; nothing in the field
        // before a pick, nor marked there.
        #expect(host.document == "你好")
        #expect(host.marked.isEmpty)
        #expect(host.preedit.contains("of"), "\(host.preedit)")
        let panel = try #require(host.panel)
        #expect(panel.rows.map(\.text).prefix(2) == ["你", "無"])
        #expect(panel.highlighted == 0)
        host.press(FakeHost.space)
        #expect(host.document == "你好你")

        // One letter, one candidate: nothing goes in by itself; x and z are codes as the data has them (的, 我).
        host.type("x")
        #expect(engine.rawInput == "x" && host.document == "你好你")
        #expect(host.panel?.rows.map(\.text) == ["的"])
        host.press(FakeHost.space)
        host.type("z")
        #expect(engine.rawInput == "z" && host.document == "你好你的")
        host.press(FakeHost.space)
        #expect(host.document == "你好你的我")

        // A digit picks its row; the next row is chosen with pinyin's keys in each layout (side by side, the default:
        // → moves; in a column: ↓ moves), and Space picks the row chosen.
        host.type("of")
        host.type("2")
        #expect(host.document == "你好你的我無")
        host.type("hi")
        host.press(FakeHost.right)
        #expect(host.panel?.highlighted == 1)
        host.press(FakeHost.space)
        #expect(host.document == "你好你的我無我")
        box.config.candidateLayout = .vertical
        _ = host.session.applySettings()  // as the shell does when the settings change
        host.type("hi")
        host.press(FakeHost.down)
        #expect(host.panel?.highlighted == 1)
        host.press(FakeHost.space)
        #expect(host.document == "你好你的我無我我")

        // A phrase as Rime gives it.
        host.type("ofhi")
        #expect(host.panel?.rows.first?.text == "你的")
        host.press(FakeHost.space)
        #expect(host.document == "你好你的我無我我你的")

        // Esc drops what is typed.
        host.type("a")
        host.press(FakeHost.escape)
        #expect(engine.rawInput.isEmpty && host.document == "你好你的我無我我你的")
        #expect(host.panel?.rows.contains { $0.text == "日" } != true)

        // Back to full pinyin: the next key types it again.
        box.config.pinyinScheme = "full"
        host.type("nihao")
        #expect(engine.selected.last == "rime_ice")
        host.press(FakeHost.space)
        #expect(host.document == "你好你的我無我我你的你好")
    }

    @Test func atCommandsAreStillFoundByLatinLetters() {
        var config = Config.default
        config.setOrder([Language.chinese, .english])
        config.pinyinScheme = "quick5"
        let fixed = config
        let host = level({ fixed }, engine: QuickEngine())
        host.type("@im")
        #expect(host.composer.paletteMatches.contains { $0.name == "improve" })
        #expect(host.composer.oneAt?.letters == "im")
        #expect(host.document.isEmpty)
    }

    // MARK: What goes with pinyin and what doesn't

    @Test func englishWordsDoNotJoinQuickCandidates() {
        var config = Config.default
        config.setOrder([Language.chinese, .english])
        config.pinyinScheme = "quick5"
        config.englishWords = ["Bedrock"]
        let fixed = config
        let engine = QuickEngine()
        let host = level({ fixed }, engine: engine)
        host.type("bedrock")
        #expect(engine.selected.last == "quick5")
        #expect(host.composer.engine?.snapshot().candidates.contains { $0.text == "Bedrock" } != true)
        #expect(host.panel?.rows.contains { $0.text == "Bedrock" } != true)
    }

    @Test func lettersPutInAsTypedAreNotLearnedAsEnglishWords() {
        let engine = EnglishWordsEngine(base: QuickEngine(), dictionary: EnglishDictionary([]), words: ["Bedrock"])
        var learned: [String] = []
        engine.rawCommitted = { learned.append($0) }
        #expect(engine.selectSchema("quick5"))
        #expect(engine.scheme == .quick)
        for letter in "bed".utf8 { _ = engine.processKey(Int32(letter), mask: 0) }
        #expect(!engine.snapshot().candidates.map(\.text).contains("Bedrock"))
        _ = engine.processKey(RimeKey.returnKey, mask: 0)
        _ = engine.takeCommit()
        #expect(learned.isEmpty, "Quick codes are no English words: \(learned)")
    }

    // MARK: Its patch

    @Test func quicksPatchHasTheRemovedCandidatesButNoFuzzyPinyinPersonalDictionariesOrShapeCodes() throws {
        let (root, schema, user) = try rimeFolders()
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("team.dict.yaml")
        try "---\nname: team\nversion: \"1\"\n...\n霁鸢星槎\tji yuan xing cha\n".write(to: source, atomically: true, encoding: .utf8)
        let store = PersonalDictionaryStore(userDirectory: user, schema: schema)
        _ = try store.importDictionary(from: source, fuzzyPinyin: ["n-l"], characters: .hongkong, scheme: .quick)
        let ice = try String(contentsOf: user.appendingPathComponent(FuzzyPinyin.fileName), encoding: .utf8)
        #expect(ice.contains("derive/^n/l/") && ice.contains("allinoneime_personal"), "full pinyin keeps them")
        let patch = user.appendingPathComponent("quick5.custom.yaml")
        func text() throws -> String { try String(contentsOf: patch, encoding: .utf8) }
        let quick = try text()
        #expect(quick.contains("lua_filter@*\(RemovedCandidates.luaFilter)"), "\(quick)")
        #expect(!quick.contains("derive/"), "no fuzzy pinyin: \(quick)")
        #expect(!quick.contains("allinoneime_personal"), "no pinyin personal dictionaries: \(quick)")
        // Words learned stay in Quick's own user dictionary.
        #expect(!quick.contains("user_dict: rime_ice"), "\(quick)")

        _ = try FuzzyPinyin.apply(["n-l"], characters: .hongkong, scheme: .quick, shapeCode: .moqi, schema: schema, userDir: user)
        #expect(try !text().contains(ShapeCode.luaFilter), "no shape codes in Quick")
        #expect(try !text().contains("derive/"))
    }

    /// The spec's own patch: the reverse lookup on rime-ice's dictionary (the app has no luna_pinyin), ";" punctuation
    /// (only " " and "'" delimit, as Wubi's), a tap of Shift commits the text (as Wubi's), nothing goes in by itself.
    @Test func quicksPatchSetsTheLookupTheDelimiterShiftAndNoAutoSelect() throws {
        let (root, schema, user) = try rimeFolders()
        defer { try? FileManager.default.removeItem(at: root) }
        #expect(try FuzzyPinyin.apply([], characters: .hongkong, scheme: .quick, schema: schema, userDir: user) == .written)
        let patch = try String(contentsOf: user.appendingPathComponent("quick5.custom.yaml"), encoding: .utf8)
        #expect(patch.contains("reverse_lookup/dictionary: rime_ice"), "\(patch)")
        #expect(patch.contains("reverse_lookup/prism: rime_ice"), "\(patch)")
        #expect(patch.contains(#"speller/delimiter: " '""#), "\(patch)")
        #expect(patch.contains("speller/auto_select: false"), "\(patch)")
        #expect(patch.contains("Shift_L: commit_text") && patch.contains("Shift_R: commit_text"), "\(patch)")
        #expect(!patch.contains("luna_pinyin") && !patch.contains("luna_quanpin"), "\(patch)")
    }

    /// The characters, on Quick's own switch (its dictionary is in Traditional ones): `simplification` on at the start of
    /// every session, converting into the characters chosen (Simplified t2s, Taiwan t2tw, Hong Kong t2hk), Traditional
    /// ones with their quotation marks; never rime-ice's Simplified-to-Traditional conversion.
    @Test func quicksPatchCarriesTheCharacters() throws {
        let (root, schema, user) = try rimeFolders()
        defer { try? FileManager.default.removeItem(at: root) }
        let patch = user.appendingPathComponent("quick5.custom.yaml")
        func text() throws -> String { try String(contentsOf: patch, encoding: .utf8) }
        let cases: [(ChineseCharacters, String)] = [(.simplified, "t2s.json"), (.taiwan, "t2tw.json"), (.hongkong, "t2hk.json")]
        for (characters, openCC) in cases {
            _ = try FuzzyPinyin.apply([], characters: characters, scheme: .quick, schema: schema, userDir: user)
            let written = try text()
            #expect(written.contains("switches/@2/reset: 1"), "\(characters): quick5's simplification switch is its third: \(written)")
            #expect(written.contains("simplifier/opencc_config: \(openCC)"), "\(characters): \(written)")
            for other in cases.map(\.1) where other != openCC {
                #expect(!written.contains(other), "\(characters): only \(openCC): \(written)")
            }
            #expect(!written.contains("s2twp.json") && !written.contains("s2hk.json") && !written.contains("traditionalization"),
                    "\(characters): no rime-ice conversion on Quick: \(written)")
            let quoted = written.contains("「") && written.contains("」") && written.contains("『") && written.contains("』")
            #expect(quoted == characters.isTraditional, "\(characters): Traditional quotation marks only for Traditional: \(written)")
        }
    }

    /// The switch is found by its name in the schema, wherever it is.
    @Test func theSwitchIsFoundByItsName() throws {
        let moved = Self.quickSchema.replacingOccurrences(of: "  - name: simplification\n",
                                                          with: "  - name: extended_charset\n    states: [ 通用, 增廣 ]\n  - name: simplification\n")
        try #require(moved != Self.quickSchema)
        let (root, schema, user) = try rimeFolders(quickSchema: moved)
        defer { try? FileManager.default.removeItem(at: root) }
        _ = try FuzzyPinyin.apply([], characters: .simplified, scheme: .quick, schema: schema, userDir: user)
        let written = try String(contentsOf: user.appendingPathComponent("quick5.custom.yaml"), encoding: .utf8)
        #expect(written.contains("switches/@3/reset: 1") && !written.contains("switches/@2/reset"), "\(written)")
        #expect(written.contains("simplifier/opencc_config: t2s.json"), "\(written)")
    }

    @Test func quicksPatchAndSchemaListNeverReplaceTheUsersOwn() throws {
        let (root, schema, user) = try rimeFolders()
        defer { try? FileManager.default.removeItem(at: root) }
        let patch = user.appendingPathComponent("quick5.custom.yaml")
        #expect(try FuzzyPinyin.apply([], characters: .hongkong, scheme: .quick, schema: schema, userDir: user) == .written)
        #expect(FileManager.default.fileExists(atPath: patch.path))
        // Another way picked: the app's Quick patch goes (only what is used is deployed).
        _ = try FuzzyPinyin.apply([], characters: .hongkong, scheme: .full, schema: schema, userDir: user)
        #expect(!FileManager.default.fileExists(atPath: patch.path))
        // The user's own is left as it is.
        let mine = "patch:\n  menu/page_size: 9\n"
        try mine.write(to: patch, atomically: true, encoding: .utf8)
        _ = try FuzzyPinyin.apply([], characters: .hongkong, scheme: .quick, schema: schema, userDir: user)
        #expect(try String(contentsOf: patch, encoding: .utf8) == mine)

        // The schema list names Quick's schema; a user's own list is left alone.
        let list = user.appendingPathComponent("default.custom.yaml")
        #expect(try PinyinScheme.applySchemaList(.quick, userDir: user) == .written)
        let listed = try #require(PinyinScheme.listedSchemas(String(contentsOf: list, encoding: .utf8)))
        #expect(listed == ["rime_ice", "quick5"], "\(listed)")
        #expect(try PinyinScheme.applySchemaList(.quick, userDir: user) == .unchanged)
        // Wubi picked after: its list, not Quick's.
        #expect(try PinyinScheme.applySchemaList(.wubi, userDir: user) == .written)
        #expect(try PinyinScheme.listedSchemas(String(contentsOf: list, encoding: .utf8)) == ["rime_ice", "wubi86"])
        let theirs = "patch:\n  schema_list:\n    - schema: luna_pinyin\n"
        try theirs.write(to: list, atomically: true, encoding: .utf8)
        #expect(try PinyinScheme.applySchemaList(.quick, userDir: user) == .userFile)
        #expect(try String(contentsOf: list, encoding: .utf8) == theirs)
    }
}
