import Foundation
import Testing

struct ChineseStartWiringTests {
    static func body(_ function: String, in file: String) throws -> String {
        String(try #require(InputMenuWritesTests.body(of: function, in: InputMenuWritesTests.source(file)), "\(file): no \(function)"))
    }

    @Test func theLaunchCountsItsStartAndTheCommandLineDoesnt() throws {
        #expect(try Self.body("launch", in: "LanguagePacks.swift").contains("RimeStartup.start(by: .launch)"))
        #expect(try Self.body("prepareDictionaries", in: "main.swift").contains("RimeStartup.start(by: .commandLine)"))
        #expect(try Self.body("begin", in: "ChineseStart.swift").contains("guard asker != .commandLine else { return .normal }"))
    }

    @Test func aStartIsCountedBeforeLibrimeStartsAndNoneIsMadeWhenSkipped() throws {
        let start = try Self.body("start", in: "LanguagePacks.swift")
        let counted = try #require(start.range(of: "ChineseStart.begin(pack: deployed, by: asker)"))
        let skipped = try #require(start.range(of: "guard start != .skipped else { return }"))
        let librime = try #require(start.range(of: "try RimeService.shared.start("))
        #expect(counted.upperBound < skipped.lowerBound && skipped.upperBound < librime.lowerBound)
        #expect(start.contains("|| start == .rebuilding"), "a rebuild has librime check every dictionary")
    }

    @Test func aStartThatWorkedFailedOrWasQuitIsNoCrash() throws {
        let ready = try Self.body("check", in: "RimeReadinessLogger.swift")
        #expect(ready.components(separatedBy: "} else").first?.contains("ChineseStart.workedSoon()") == true)
        let failed = try #require(Self.body("start", in: "LanguagePacks.swift").components(separatedBy: "could not start Rime").last)
        #expect(failed.contains("ChineseStart.endedWithoutCrash()"))
        let quit = try Self.body("finishQuit", in: "main.swift")
        #expect(quit.contains("ChineseStart.endBeforeExit()") && !quit.contains("RimeService.shutDownBeforeExit()"))
    }

    @Test func anUpdateIsLookedForAtOnceOnlyWhenChecksAreOn() throws {
        #expect(try Self.body("checkAfterCrashes", in: "ChineseStart.swift")
            .contains("guard checksInBackground, LiveConfig.current.checkForUpdates else { return }"))
    }
}
