import Foundation
import Testing

/// The child in RimeExitWaitAcceptanceTests exercises the real session lifecycle. Check the two connections
/// in the Mac executable too, since the child asks for prewarming itself.
struct RimeReadinessAcceptanceTests {
    @Test func theAppPreparesASessionWhenLibrimeIsReady() throws {
        let packs = try InputMenuWritesTests.source("LanguagePacks.swift")
        #expect(packs.contains("RimeReadinessLogger.shared.start()"))
        let logger = try InputMenuWritesTests.source("RimeReadinessLogger.swift")
        let check = try #require(InputMenuWritesTests.body(of: "check", in: logger))
        let ready = try #require(check.range(of: "if RimeService.shared.isReady"))
        let branch = check[ready.upperBound...].components(separatedBy: "} else").first
        #expect(branch?.contains("prewarmSession()") == true)
    }

    @Test func theKeyboardRequestsASessionInsideASignpostInterval() throws {
        let services = try InputMenuWritesTests.source("SessionServices+Mac.swift")
        let levelOne = try #require(services.range(of: "services.levelOne = {"))
        let request = services[levelOne.upperBound...].prefix { $0 != "}" }
        #expect(request.contains("RimeReadinessLogger.makeSession()"))
        let logger = try InputMenuWritesTests.source("RimeReadinessLogger.swift")
        let session = try #require(InputMenuWritesTests.body(of: "makeSession", in: logger))
        let begin = try #require(session.range(of: ".beginInterval("))
        #expect(session[begin.upperBound...].contains("RimeService.shared.makeSession()"))
        #expect(session[begin.upperBound...].contains(".endInterval("))
    }
}
