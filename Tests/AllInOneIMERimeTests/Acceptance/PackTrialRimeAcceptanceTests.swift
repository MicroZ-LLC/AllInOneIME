import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

@Suite("A Chinese pack on trial: librime", .enabled(if: RimePackOnTrial.runs, RimePackOnTrial.needs))
struct PackTrialRimeAcceptanceTests {
    typealias Rime = RimePackOnTrial

    static let words: [PinyinScheme: String] = [.full: "nihao", .xiaohe: "nihc", .zhuyin: "su3cl3", .wubi: "wqvb", .quick: "of"]

    @Test(arguments: words.keys.sorted { $0.rawValue < $1.rawValue })
    func aHealthyPackPassesAndTheNextSessionTypesAsANewOne(scheme: PinyinScheme) throws { try Rime.run("trial-healthy-\(scheme.rawValue)") }

    @Test(arguments: [PinyinScheme.full, .xiaohe])
    func aPackThatGivesOnlyEnglishWordsIsRefused(scheme: PinyinScheme) throws { try Rime.run("trial-english-\(scheme.rawValue)") }

    @Test func inZhuyinSpaceKeepsTheWordInTheLineAfterAGoodTrialAndReturnPutsItIn() throws { try Rime.run("trial-then-zhuyin") }

    @Test func inFullPinyinSpaceStillPutsTheWordInAtOnceAfterAGoodTrial() throws { try Rime.run("trial-then-pinyin") }

    enum Broken: String, CaseIterable, Sendable { case theFilterItself, whatTheFilterNeeds }

    @Test(arguments: Broken.allCases)
    func aPackWhoseScriptFailsWhenItRunsIsRefusedAndTheOldScriptRunsAgain(broken: Broken) throws {
        try Rime.run("trial-broken-\(broken.rawValue)")
    }

    enum Renewed: String, CaseIterable, Sendable { case theHelperOfTheSameFilter, aNewFilterWithTheChangedHelper }

    @Test(arguments: Renewed.allCases)
    func aPackWithChangedScriptsPassesAndTheyRunAtOnce(renewed: Renewed) throws { try Rime.run("trial-renewed-\(renewed.rawValue)") }

    enum End: String, CaseIterable, Sendable {
        case inTheTrial, onTheWayBack

        var step: Rime.Step { self == .inTheTrial ? .asks("1.2.0") : .reloads("1.1.0") }
    }

    @Test(arguments: End.allCases)
    func ifTheAppEndsAtOnceTheNextStartDeploysThePackThatWasPutBack(end: End) throws {
        try Rime.run("trial-ends-\(end.rawValue)", "trial-next-start-\(end.rawValue)")
    }

    private static func healthy(_ scheme: PinyinScheme, _ word: String) -> Rime.Scenario {
        { root in
            let rime = try Rime.started(root, scheme)
            #expect(try rime.takes("1.2.0"), "a healthy pack was refused")
            #expect(RimeService.shared.sessionState.withLock { $0.prepared } != nil, "the session of the trial is the next one")
            let next = try rime.session(), new = try rime.session()
            let keys = word + " \r" + word + "\r"
            let (typedInTheNext, typedInANew) = (typed(keys, in: next), typed(keys, in: new))
            #expect(typedInTheNext == typedInANew)
            #expect(typedInANew.contains { $0.contains("你") }, "the control: \(typedInANew)")
        }
    }

    private static func typed(_ keys: String, in session: RimeSession) -> [String] {
        keys.map { key in
            _ = session.processKey(key == "\r" ? RimeKey.returnKey : Int32(key.asciiValue ?? 0), mask: 0)
            let name = key == "\r" ? "Return" : key == " " ? "Space" : String(key)
            return "\(name): in the line \(session.snapshot().preedit), put in \(session.takeCommit() ?? "nothing")"
        }
    }

    private static func onlyEnglish(_ scheme: PinyinScheme) -> Rime.Scenario {
        { root in
            let rime = try Rime.started(root, scheme), onTrial = Locked<[String]>(initialState: [])
            let isTaken = try rime.takes("1.2.0", changed: Rime.namingAMissingDictionary(scheme)) { step in
                guard step == .asks("1.2.0") else { return }
                let shown = try rime.shown("ni")
                onTrial.withLock { $0 = shown }
            }
            let shown = onTrial.withLock { $0 }
            try #require(!shown.isEmpty && !shown.contains { $0.containsHan }, "the control, ni gives only English words: \(shown)")
            #expect(!isTaken, "\(shown) counted as typing Chinese")
            #expect(try rime.shown("ni").contains("你"), "the pack before it types again")
        }
    }

    private static func filter(calling word: String) -> String {
        """
        local words = require("trial_words")
        return function(input, env)
          local first = true
          for candidate in input:iter() do
            if first then yield(Candidate("trial", candidate.start, candidate._end, words.\(word)(), "")) end
            first = false
            yield(candidate)
          end
        end
        """
    }

    private static let oldWords = #"return { word = function() return "旧脚本" end }"#
    private static let oldScripts = Rime.withFilter("trial_filter", filter(calling: "word"), words: oldWords)

    private static func startedWithOldScripts(_ root: URL) throws -> Rime {
        let rime = try Rime.started(root, with: oldScripts), shown = try rime.shown("ni")
        try #require(shown.contains("旧脚本") && shown.contains("你"), "the control, the pack's filter runs: \(shown)")
        return rime
    }

    private static func fails(_ broken: Broken) -> Rime.Scenario {
        { root in
            let rime = try startedWithOldScripts(root)
            let scripts = switch broken {
            case .theFilterItself:
                Rime.withFilter("trial_filter", #"return function(input, env) error("it fails when it runs") end"#, words: oldWords)
            case .whatTheFilterNeeds:
                Rime.withFilter("trial_filter", filter(calling: "word"), words: "return {}")
            }
            #expect(try !rime.takes("1.2.0", changed: scripts), "a pack whose filter fails passed the trial")
            let shown = try rime.shown("ni")
            #expect(shown.contains("旧脚本") && shown.contains("你"), "the pack before it doesn't type as before: \(shown)")
        }
    }

    private static func runs(_ renewed: Renewed) -> Rime.Scenario {
        { root in
            let rime = try startedWithOldScripts(root)
            let scripts = switch renewed {
            case .theHelperOfTheSameFilter:
                Rime.withFilter("trial_filter", filter(calling: "word"), words: #"return { word = function() return "新脚本" end }"#)
            case .aNewFilterWithTheChangedHelper:
                Rime.withFilter("trial_filter_two", filter(calling: "newWord"), words: #"return { newWord = function() return "新脚本" end }"#)
            }
            #expect(try rime.takes("1.2.0", changed: scripts), "a right pack was refused")
            let shown = try rime.shown("ni")
            #expect(shown.contains("新脚本") && !shown.contains("旧脚本") && shown.contains("你"), "\(shown)")
        }
    }

    private static func ends(_ end: End) -> Rime.Scenario {
        { root in
            let rime = try Rime.started(root)
            _ = try rime.takes("1.2.0", changed: Rime.namingAMissingDictionary(.full)) { step in
                if step == end.step { Rime.endTheProcess("trial-ends-\(end.rawValue)") }
            }
            Issue.record("the switch never came to \(end.step)")
        }
    }

    private static func startsAgain(_ end: End) -> Rime.Scenario {
        { root in
            let rime = try Rime(root)
            #expect(rime.store.settle(Rime.pack) == (end == .inTheTrial))
            #expect(rime.version == "1.1.0")
            try rime.startWithOnlyTheDateOfThePackToSayThatItChanged()
            #expect(RimeService.shared.deploymentStatus == .succeeded, "what the refused pack left deployed is used")
            let shown = try rime.shown("ni")
            #expect(shown.contains("你"), "\(shown)")
        }
    }

    private static let zhuyinAfterAGoodTrial: Rime.Scenario = { root in
        let rime = try Rime.started(root, .zhuyin)
        #expect(try rime.takes("1.2.0"))
        let next = try rime.session()
        type("su3cl3", into: next)
        #expect(next.processKey(RimeKey.space, mask: 0))
        #expect(next.takeCommit() == nil, "Space put the word in at once")
        #expect(next.snapshot().preedit == "你好")
        #expect(next.processKey(RimeKey.returnKey, mask: 0))
        #expect(next.takeCommit() == "你好" && !next.snapshot().isComposing)
    }

    private static let pinyinAfterAGoodTrial: Rime.Scenario = { root in
        let rime = try Rime.started(root)
        #expect(try rime.takes("1.2.0"))
        let next = try rime.session()
        for (key, putIn) in [(RimeKey.space, "你好"), (RimeKey.returnKey, "nihao")] {
            type("nihao", into: next)
            #expect(next.processKey(key, mask: 0))
            #expect(next.takeCommit() == putIn && !next.snapshot().isComposing)
        }
    }

    static let scenarios: [String: Rime.Scenario] = {
        var all = ["trial-then-zhuyin": zhuyinAfterAGoodTrial, "trial-then-pinyin": pinyinAfterAGoodTrial]
        for (scheme, word) in words { all["trial-healthy-\(scheme.rawValue)"] = healthy(scheme, word) }
        for scheme in [PinyinScheme.full, .xiaohe] { all["trial-english-\(scheme.rawValue)"] = onlyEnglish(scheme) }
        for broken in Broken.allCases { all["trial-broken-\(broken.rawValue)"] = fails(broken) }
        for renewed in Renewed.allCases { all["trial-renewed-\(renewed.rawValue)"] = runs(renewed) }
        for end in End.allCases {
            all["trial-ends-\(end.rawValue)"] = ends(end)
            all["trial-next-start-\(end.rawValue)"] = startsAgain(end)
        }
        return all
    }()
}
