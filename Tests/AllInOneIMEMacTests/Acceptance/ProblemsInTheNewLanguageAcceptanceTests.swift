import Testing

@Suite(.serialized, .removesItsScratch)
struct ProblemsInTheNewLanguageAcceptanceTests {
    typealias Language = SettingsLanguageWhileOpenAcceptanceTests

    @Test(arguments: ["common.sync", "common.page", "common.checking", "privacy.page"])
    func theWordsOfAProblemFollowTheInterfaceLanguageWithinTwoSeconds(_ place: String) throws {
        try Language.expectNothingOld(place)
    }

    @Test func thePageCanComeBackWhileACheckInTheOldLanguageIsGoingOn() throws {
        let told = try SettingsNames.runs.pages.get()
        for (language, problem) in [("en", "The Chinese language pack isn't installed"), ("zh-Hans", "中文语言包没有装")] {
            let during = told.texts(SettingsNames.at, language, "common.checking.during")
            #expect(during.first == language && during.contains(problem), "a check that began in \(language): \(during)")
        }
    }
}
