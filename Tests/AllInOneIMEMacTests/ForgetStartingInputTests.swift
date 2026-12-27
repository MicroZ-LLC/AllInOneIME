import Foundation
import Testing

struct ForgetStartingInputTests {
    @Test func forgettingAnAppsStartingInputSwitchesTheFieldAtOnce() throws {
        let profiles = try AuditCSource.code("Sources/AllInOneIME/AppProfiles.swift")
        let forget = try AuditCSource.block(profiles, "func forgetAppStartingInput(")
        let forgotten = try #require(forget.range(of: "store.forget("), "\(forget)")
        #expect(forget[forgotten.upperBound...].contains("applySettings()"), "the field keeps the forgotten input until it's left:\n\(forget)")
    }

    @Test func forgetAllIsOnWhileAnythingWithoutARowIsKept() throws {
        let sheet = try AuditCSource.code("Sources/AllInOneIME/LearnedSettings.swift")
        let button = try #require(sheet.range(of: "model.forgetAllLearned()"))
        let modifiers = sheet[button.upperBound...].prefix(200)
        #expect(modifiers.contains("!LearnedShared.store.keepsAnything"), "the count of Shift hints has no row:\n\(modifiers)")
    }
}
