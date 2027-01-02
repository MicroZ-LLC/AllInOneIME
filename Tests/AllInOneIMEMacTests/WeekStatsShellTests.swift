import Foundation
import Testing

struct WeekStatsShellTests {
    @Test func theCopiedNoticeGoesToTheFieldThatAsked() throws {
        let source = try AppAutocompleteDestinationTests.source("InputController.swift")
        let part = try #require(AppAutocompleteDestinationTests.part(source, from: "case .platform(.copyWeekStatsImage):",
                                                                     to: "if rowByKey == true, !keepKey"))
        #expect(!part.contains("activeController"), "\(part)")
        #expect(part.contains("let asked = fieldSession"), "\(part)")
        #expect(part.contains("guard let self, self.fieldSession == asked else { return }"), "\(part)")
        #expect(part.contains("self.apply(self.session.weekStatsImageCopied(copied), client: nil)"), "\(part)")
    }

    @Test func forgetAllForgetsAtTheClick() throws {
        let source = try AppAutocompleteDestinationTests.source("SettingsModel+Learned.swift")
        let body = try #require(InputMenuWritesTests.body(of: "forgetWeekStats", in: source))
        #expect(body.contains("WeekStatsShared.store.forgetAll()"), "\(body)")
        #expect(!body.contains("Task") && !body.contains("await"), "\(body)")
        let all = try #require(InputMenuWritesTests.body(of: "forgetAllLearned", in: source))
        #expect(all.contains("forgetWeekStats()") && !all.contains("Task"), "\(all)")
    }

    @Test func ownCommandsAreKeptByTheNamesTheStatsCount() throws {
        let source = try AppAutocompleteDestinationTests.source("WeekStatsSettings.swift")
        let body = try #require(InputMenuWritesTests.body(of: "keepOwnCommands", in: source))
        #expect(body.contains("store.stats.keepCommands(WeekStats.ownCommandNames(config), from: .own)"), "\(body)")
    }
}
