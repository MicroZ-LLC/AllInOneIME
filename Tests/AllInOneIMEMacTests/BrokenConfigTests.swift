import Foundation
import Testing

struct BrokenConfigTests {
    static let destructive = [("ClipboardHistory.swift", "tick"), ("Suggestions.swift", "settingsChanged"),
                              ("LanguagePacks.swift", "start"), ("PersonalDictionariesSettings.swift", "change")]

    @Test(arguments: destructive)
    func itGoesByTheFileOnlyAsItParses(_ file: String, _ function: String) throws {
        let body = try #require(InputMenuWritesTests.body(of: function, in: try InputMenuWritesTests.source(file)), "\(file): \(function)")
        #expect(body.contains("LiveConfig.currentIfValid"), "\(file): \(function)")
        #expect(!Self.readsTheDefaults(body), "\(file): \(function)")
    }

    @Test func theSessionsAreToldWhetherTheSettingsAreTheUsers() throws {
        let body = try #require(InputMenuWritesTests.body(of: "services", in: try InputMenuWritesTests.source("Suggestions.swift")))
        #expect(body.contains("services.settingsValid = { MainActor.assumeIsolated { LiveConfig.currentIfValid != nil } }"))
    }

    @Test func syncsFuzzyPinyinGoesByTheFileAsItParses() throws {
        let body = try #require(InputMenuWritesTests.body(of: "applyLive", in: try InputMenuWritesTests.source("ICloudSyncController.swift")))
        let code = body.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        #expect(code.contains(#"if report.configKeys.contains("fuzzyPinyin") || report.configKeys.contains("chineseCharacters") || report.configKeys.contains("pinyinScheme") || report.configKeys.contains("shapeCode"), let valid = LiveConfig.currentIfValid { RimeFuzzy.apply(valid.fuzzyPinyin, characters: valid.typedChinese, scheme: valid.typedPinyin, shapeCode: valid.typedShapeCode) }"#))
    }

    @Test(arguments: [("InputController.swift", "activateServer"), ("main.swift", "runServer")])
    func followingTheSystemsLanguagesGoesByTheFileAsItParses(_ file: String, _ function: String) throws {
        let body = try #require(InputMenuWritesTests.body(of: function, in: try InputMenuWritesTests.source(file)), "\(file): \(function)")
        #expect(body.contains("RimeFuzzy.follow(LiveConfig.currentIfValid)"), "\(file): \(function)")
        #expect(!body.contains("RimeFuzzy.follow(LiveConfig.current)"), "\(file): \(function)")
    }

    static func readsTheDefaults(_ text: Substring) -> Bool {
        text.ranges(of: "LiveConfig.current").contains { !text[$0.upperBound...].hasPrefix("IfValid") }
    }
}
