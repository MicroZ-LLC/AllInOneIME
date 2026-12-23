import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

@Suite(.serialized, .enabled(if: PackTypingWorker.runs, "rime-data is no language pack (make test-pack installs one)"))
struct PackTypingTests {
    struct Word: Sendable {
        let syllables: [String]
        let text: String
    }

    static let words = [Word(syllables: ["ni", "hao"], text: "你好"), Word(syllables: ["zhong", "guo"], text: "中国"),
                        Word(syllables: ["wo", "men"], text: "我们")]
    static let hasScriptsAndQuick = PackTypingWorker.isAtLeast("1.1.0")
    static let earlier: Comment = "a pack from before 1.1.0, which brought this"

    static func report(typing keys: [String], in scheme: PinyinScheme, _ shapeCode: ShapeCode? = nil) throws -> PackTypingWorker.Report {
        try PackTypingWorker.run([.deploy(scheme: scheme.rawValue, shapeCode: shapeCode?.rawValue)] + keys.map(PackTypingWorker.Step.type))
    }

    static let fullPinyin: Result<PackTypingWorker.Report, Error> = Result {
        try report(typing: words.map { $0.syllables.joined() } + ["rq", "nl", "cC1+2"], in: .full)
    }

    @Test(arguments: words)
    func fullPinyinTypesTheWord(_ word: Word) throws {
        let typed = try Self.fullPinyin.get()[word.syllables.joined()]
        #expect(typed.offers(word.text), "\(typed)")
    }

    @Test func theTableOfThePackIsUsedAsItIs() throws {
        let made = try Self.fullPinyin.get().userFiles.filter { $0.hasPrefix("build/rime_ice.table") }
        #expect(made.isEmpty, "librime made it again from the dictionaries, as every user's Mac would have to")
    }

    static func keys(_ word: Word, in scheme: PinyinScheme) throws -> String {
        try word.syllables.map { syllable in
            let spellings = SpellingAlgebra.apply(scheme.algebra, to: [syllable]).filter { $0.count == 2 }
            return try #require(spellings.min(), "\(scheme) has no keys for \(syllable)")
        }.joined()
    }

    @Test(arguments: PinyinScheme.shuangpin)
    func shuangpinTypesTheWords(_ scheme: PinyinScheme) throws {
        let keys = try Self.words.map { try Self.keys($0, in: scheme) }
        let report = try Self.report(typing: keys, in: scheme)
        for (keys, word) in zip(keys, Self.words) {
            #expect(report[keys].offers(word.text), "\(report[keys])")
        }
    }

    @Test func zhuyinTypesAWord() throws {
        let typed = try Self.report(typing: ["su3cl3"], in: .zhuyin)["su3cl3"]
        #expect(typed.offers("你好"), "\(typed)")
    }

    @Test func wubiTypesAWord() throws {
        let typed = try Self.report(typing: ["wqvb"], in: .wubi)["wqvb"]
        #expect(typed.offers("你好"), "\(typed)")
    }

    @Test(.enabled(if: hasScriptsAndQuick, earlier)) func quickTypesACharacter() throws {
        let typed = try Self.report(typing: ["of"], in: .quick)["of"]
        #expect(typed.offers("你"), "\(typed)")
    }

    @Test(.enabled(if: hasScriptsAndQuick, earlier)) func theCangjieShapeCodePicksACharacter() throws {
        let report = try Self.report(typing: ["yu", "yu`nm"], in: .full, .cangjie)
        let all = report["yu"], picked = report["yu`nm"]
        #expect(picked.offers("鱼"), "\(picked)")
        #expect(!all.candidates.allSatisfy(picked.offers), "the code leaves nothing out: \(all), \(picked)")
    }

    @Test(.enabled(if: hasScriptsAndQuick, earlier)) func rqGivesTodaysDate() throws {
        let report = try Self.fullPinyin.get(), typed = report["rq"]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        let today = ["yyyy-MM-dd", "yyyy/MM/dd", "yyyy.MM.dd", "yyyyMMdd", "yyyy年M月d日"].flatMap { form in
            formatter.dateFormat = form
            return [formatter.string(from: report.began), formatter.string(from: report.ended)]
        }
        #expect(today.contains(where: typed.offers), "\(typed)")
    }

    @Test(.enabled(if: hasScriptsAndQuick, earlier)) func nlGivesALunarDate() throws {
        let typed = try Self.fullPinyin.get()["nl"]
        let day = #"[正一二三四五六七八九十冬腊]月(初[一二三四五六七八九十]|[十廿二三])"#
        #expect(typed.candidates.contains { $0.range(of: day, options: .regularExpression) != nil }, "\(typed)")
    }

    @Test(.enabled(if: hasScriptsAndQuick, earlier)) func cCGivesTheResultOfASum() throws {
        let typed = try Self.fullPinyin.get()["cC1+2"]
        #expect(typed.offers("3"), "\(typed)")
    }

    static let deploy = PackTypingWorker.Step.deploy(scheme: PinyinScheme.full.rawValue, shapeCode: nil)

    @Test func aRemovedCandidateStaysAway() throws {
        let typed = try PackTypingWorker.run([Self.deploy, .type("nihao"), .remove(["你好"]), .type("nihao"),
                                              .replacePack, Self.deploy, .type("nihao")]).typed
        try #require(typed.count == 3)
        #expect(typed[0].offers("你好"), "before it is removed: \(typed[0])")
        #expect(!typed[1].offers("你好") && !typed[1].candidates.isEmpty, "removed: \(typed[1])")
        #expect(!typed[2].offers("你好") && !typed[2].candidates.isEmpty, "removed, then the pack changed: \(typed[2])")
    }

    @Test func aLearnedWordSurvivesAChangeOfThePack() throws {
        let report = try PackTypingWorker.run([Self.deploy, .type("wanlu"), .learn(["碗", "鹿"], keys: "wanlu"), .type("wanlu"),
                                               .replacePack, Self.deploy, .type("wanlu")])
        let typed = report.typed
        try #require(typed.count == 3)
        #expect(!typed[0].offers("碗鹿"), "no word of the dictionaries: \(typed[0])")
        #expect(typed[1].offers("碗鹿"), "learned: \(typed[1])")
        #expect(typed[2].offers("碗鹿"), "learned, then the pack changed: \(typed[2])")
        #expect(report.userFiles.contains("rime_ice.userdb"), "every pack before keeps the words learned there")
    }

    @Test func theSchemaListIsOneTheCoreKnowsAsThePacks() throws {
        let text = try String(contentsOf: PackTypingWorker.pack.appendingPathComponent("default.custom.yaml"), encoding: .utf8)
        #expect(PinyinScheme.ownsSchemaList(text), "the app takes it for the user's own and never lists another scheme:\n\(text)")
        #expect(PinyinScheme.listedSchemas(text) == [PinyinScheme.fullSchema], "\(text)")
    }

    @Test(.enabled(if: PackTypingWorker.isAtLeast(LanguagePack.chinesePinyin.ownFiles?.since), "the app looks for them in a later pack"))
    func noFileTheAppLooksForIsMissing() throws {
        let own = try #require(LanguagePack.chinesePinyin.ownFiles)
        let missing = own.files.filter { !FileManager.default.fileExists(atPath: PackTypingWorker.pack.appendingPathComponent($0).path) }
        #expect(missing.isEmpty, "the app calls a pack without them damaged")
    }

    @Test(.enabled(if: hasScriptsAndQuick, earlier)) func everyScriptThatASchemaNamesIsThereAndAccepted() throws {
        let fm = FileManager.default, lua = PackTypingWorker.pack.appendingPathComponent(LanguagePackStore.luaFolder)
        let modules = LuaStandIn.modules(inSchemasOf: PackTypingWorker.pack).keys.sorted()
        #expect(!modules.isEmpty)
        for module in modules {
            let scripts = LuaStandIn.paths(of: module).map { lua.appendingPathComponent($0) }.filter { fm.fileExists(atPath: $0.path) }
            #expect(!scripts.isEmpty, "a schema names \(module), and the pack has no script of that name")
            #expect(!scripts.contains(where: LuaStandIn.isStandIn), "\(module) is the app's stand-in, which does nothing")
        }
        let copy = TestScratch.temporary("pack-typing-lua-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: copy) }
        try fm.copyItem(at: lua, to: copy)
        #expect(throws: Never.self, "the app installs no pack with these scripts") { try LanguagePackStore.validateLua(copy) }
    }

    @Test(.enabled(if: hasScriptsAndQuick, earlier)) func theScriptsRunWithoutAnError() throws {
        let errors = try Self.fullPinyin.get().luaErrors
        #expect(errors.isEmpty, "\(errors.prefix(5).joined(separator: "\n"))")
    }
}
