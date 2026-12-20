import Foundation
import Testing

struct SelfTestRimePatchTests {
    @Test func followingTheSystemsLanguagesWritesNothingInTheSelfTest() throws {
        let body = try #require(InputMenuWritesTests.body(of: "follow", in: try InputMenuWritesTests.source("RimeFuzzy.swift")))
        #expect(body.contains("Config.selfTestURL == nil"))
    }
}
