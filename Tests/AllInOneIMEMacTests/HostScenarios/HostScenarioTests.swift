import AllInOneIMECore
import AllInOneIMEMac
import Foundation
import Testing

@MainActor
struct HostScenarioTests {
    nonisolated static var folder: URL { CoreCheckout.tests.appendingPathComponent("HostScenarios", isDirectory: true) }

    nonisolated static var files: [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "hostcase" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    @Test func theScenarioFilesHoldOnEveryProfile() throws {
        try CoreCheckout.require()
        try #require(!Self.files.isEmpty, "no *.hostcase in \(Self.folder.path) (the core's checkout)")
        for file in Self.files {
            let scenario = try HostCase.parse(String(contentsOf: file, encoding: .utf8), source: file.lastPathComponent)
            for profile in scenario.profiles {
                Self.replay(scenario, on: profile)
            }
        }
    }

    @Test(arguments: HostSmokeCases.all)
    func smokeCase(_ smoke: HostSmokeCases.Case) throws {
        let scenario = try HostCase.parse(smoke.text, source: smoke.name)
        #expect(!scenario.steps.isEmpty)
        for profile in scenario.profiles {
            Self.replay(scenario, on: profile)
        }
    }

    @Test(arguments: LeavingCases.all)
    func leavingCase(_ leaving: HostSmokeCases.Case) throws {
        let scenario = try HostCase.parse(leaving.text, source: leaving.name)
        for profile in scenario.profiles {
            Self.replay(scenario, on: profile)
        }
    }

    @discardableResult
    static func replay(_ scenario: HostCase, on profile: HostProfile, sourceLocation: SourceLocation = #_sourceLocation) -> HostReplayer {
        let replayer = HostReplayer(scenario, profile: profile)
        replayer.run()
        for failure in replayer.failures {
            Issue.record("\(scenario.source) [\(profile)] \(scenario.name): \(failure)\n\(replayer.trace.suffix(30).joined(separator: "\n"))",
                         sourceLocation: sourceLocation)
        }
        return replayer
    }
}

enum HostSmokeCases {
    struct Case: Sendable, CustomTestStringConvertible {
        var name: String
        var text: String
        var testDescription: String { name }
    }

    static let all = [pinyinCommitsOnce, shiftTapSwitchesOnce, autocompleteReadsWhatTheFieldTells]

    static let pinyinCommitsOnce = Case(name: "pinyin commits once", text: #"""
        NAME   typed pinyin goes in once with Space
        PROFILES all
        LANG   chinese
        TEXT   "Hi Bob|"
        TYPE   nihao
        EXPECT panel shown
        KEY    space
        EXPECT doc "Hi Bob你好"
        EXPECT marked none
        EXPECT panel hidden
        EXPECT nolost
        EXPECT calls length<=1
        """#)

    static let shiftTapSwitchesOnce = Case(name: "a tap of Shift switches once", text: #"""
        NAME   a tap of Shift switches the language once, its copies don't
        PROFILES all
        LANG   chinese
        TEXT   "|"
        KEY    shift
        WAIT   300ms              # Electron's copies come late
        EXPECT lang english
        EXPECT switches 1
        TYPE   ok
        EXPECT doc "ok"
        KEY    shift
        WAIT   300ms
        EXPECT lang chinese
        EXPECT switches 1
        """#)

    static let autocompleteReadsWhatTheFieldTells = Case(name: "what autocomplete reads", text: #"""
        NAME   what autocomplete reads before the caret
        PROFILES all
        LANG   english
        TEXT   "Hello wor|ld"
        EXPECT context before "Hello wor"   @profile nstextview chromium electron webkit qt
        EXPECT context unreadable           @profile tellsnothing
        CLICK  inside 5
        EXPECT context before "Hello"       @profile nstextview webkit qt
        """#)
}

enum LeavingCases {
    static let all = [clickElsewhere, clickInside, closeWindow]

    static let clickElsewhere = HostSmokeCases.Case(name: "a click elsewhere leaves nothing", text: #"""
        NAME   a click elsewhere mid-composition leaves nothing of it
        PROFILES all
        LANG   chinese
        TEXT   "Hi |"
        TYPE   nihao
        EXPECT marked none
        EXPECT preedit "nihao|"
        EXPECT panel shown
        CLICK  outside
        EXPECT doc "Hi "
        EXPECT preedit none
        EXPECT panel hidden
        FOCUS  back
        TYPE   wo
        EXPECT preedit "wo"
        KEY    space
        EXPECT doc "Hi 我"
        EXPECT nolost
        """#)

    static let clickInside = HostSmokeCases.Case(name: "a click inside the field leaves nothing", text: #"""
        NAME   a click in the same field mid-composition leaves nothing of it
        PROFILES all
        LANG   chinese
        TEXT   "Hi |"
        TYPE   nihao
        CLICK  inside 0
        EXPECT doc "Hi "
        EXPECT marked none
        EXPECT preedit none
        EXPECT panel hidden
        TYPE   wo
        EXPECT preedit "wo"
        KEY    space
        EXPECT doc "我Hi "
        EXPECT nolost
        """#)

    static let closeWindow = HostSmokeCases.Case(name: "closing the window leaves nothing", text: #"""
        NAME   closing the window mid-composition leaves nothing of it
        PROFILES all
        LANG   chinese
        TEXT   "Hi |"
        TYPE   nihao
        FOCUS  closewindow
        EXPECT doc "Hi "
        EXPECT marked none
        EXPECT panel hidden
        """#)
}
