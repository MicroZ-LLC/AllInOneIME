import Foundation
import Testing

struct ChineseCrashGuardWiringTests {
    static func body(_ function: String, in file: String) throws -> String {
        String(try #require(InputMenuWritesTests.body(of: function, in: InputMenuWritesTests.source(file)), "\(file): no \(function)"))
    }

    @Test func theInputMethodWatchesItsStartsBeforeChineseStartsAndTheCommandLineDoesnt() throws {
        let launch = try Self.body("beginAndLaunchPacks", in: "ChineseStart.swift")
        let watches = try #require(launch.range(of: "ChineseCrashGuard.watchStarts()"))
        let launches = try #require(launch.range(of: "LanguagePackManager.shared.launch()"))
        #expect(watches.upperBound < launches.lowerBound)
        #expect(try !Self.body("prepareDictionaries", in: "main.swift").contains("watchStarts"))
        #expect(try Self.body("launch", in: "LanguagePacks.swift").contains("RimeStartup.start(askedByUser: false)"))
    }

    @Test func aStartIsCountedBeforeLibrimeStartsAndNoneIsMadeWhenSkipped() throws {
        let start = try Self.body("start", in: "LanguagePacks.swift")
        let counted = try #require(start.range(of: "crashGuard?.begin(deployed, askedByUser)"))
        let skipped = try #require(start.range(of: "guard start != .skipped else {"))
        let librime = try #require(start.range(of: "try RimeService.shared.start("))
        #expect(counted.upperBound < skipped.lowerBound && skipped.upperBound < librime.lowerBound)
        #expect(start.contains("|| start == .rebuilding"), "a rebuild has librime check every dictionary")
    }

    @Test func theFirstStartOfAnotherAppVersionChecksEveryDictionary() throws {
        let start = try Self.body("start", in: "LanguagePacks.swift")
        #expect(start.contains(#"let deployedHere = "\(AppVersion.string)|\(deployed)""#), "the app carries dictionaries of its own")
        #expect(start.contains("string(forKey: deployedKey) != deployedHere") && start.contains("|| dataChanged ||"))
        #expect(start.contains("set(deployedHere, forKey: deployedKey)"))
    }

    @Test func aStartThatWorkedFailedOrWasQuitIsNoCrash() throws {
        let ready = try Self.body("check", in: "RimeReadinessLogger.swift")
        #expect(ready.components(separatedBy: "} else").first?.contains("ChineseCrashGuard.workedSoon()") == true)
        #expect(ready.components(separatedBy: "workedSoon()").count == 2, "a start still not ready after 300 s hasn't worked yet")
        #expect(ready.contains("ask(every: 5)"), "it is asked on until it is ready")
        let failed = try #require(Self.body("start", in: "LanguagePacks.swift").components(separatedBy: "could not start Rime").last)
        #expect(failed.contains("crashGuard?.failed()"))
        #expect(try Self.body("watchStarts", in: "ChineseCrashGuard.swift").contains("QuitCleanup.waitFor { starts.endedOnPurpose() }"))
    }

    @Test func retryTurnsChineseOnAgainWithoutADownload() throws {
        let download = try Self.body("download", in: "LanguagePacks.swift")
        let again = try #require(download.range(of: "RimeStartup.start()"))
        let install = try #require(download.range(of: "downloads[pack.id] = (turn, Task"))
        #expect(again.upperBound < install.lowerBound)
        #expect(try Self.body("types", in: "PackTrial.swift").contains("guard !RimeStartup.isOff else { return false }"))
    }

    @Test func anUpdateInstallsEvenWhenChineseCrashedAgainAndAgain() throws {
        #expect(try Self.body("prepareDictionaries", in: "main.swift").contains("ChineseCrashGuard.startUnlessGivenUp()"))
        #expect(try Self.body("startUnlessGivenUp", in: "ChineseCrashGuard.swift").contains("guard !starts.hasGivenUp else {"))
    }
}
