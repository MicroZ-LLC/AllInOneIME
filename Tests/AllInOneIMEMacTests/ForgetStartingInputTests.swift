import Foundation
import Testing

struct ForgetStartingInputTests {
    @Test func forgettingAnAppsStartingInputSwitchesTheFieldAtOnce() throws {
        let profiles = try AuditCSource.code("Sources/AllInOneIME/AppProfiles.swift")
        let forget = try AuditCSource.block(profiles, "func forgetAppStartingInput(")
        let forgotten = try #require(forget.range(of: "store.forget("), "\(forget)")
        #expect(forget[forgotten.upperBound...].contains("applySettings()"), "the field keeps the forgotten input until it's left:\n\(forget)")
    }
}
