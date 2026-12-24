import Foundation
import Testing

@Suite("The app leaves the on-device model alone when it isn't used", .serialized)
struct OnDeviceModelUntouchedControllerTests {
    @Test func theSwitchShownWithAutocompleteOffDoesNotTouchTheModel() throws {
        let report = try Review076SecondPassChild.run("on-device-switch-off")
        #expect(report["touches"] == "0", "\(report)")
    }

    @Test func theSwitchLookedUpWithACLIAndAutocompleteOffDoesNotTouchTheModel() throws {
        let report = try Review076SecondPassChild.run("on-device-look-up-off")
        #expect(report["touches"] == "0", "\(report)")
    }

    @Test func theInputMenuInANoAIAppDoesNotTouchTheModel() throws {
        let report = try Review076SecondPassChild.run("on-device-menu-no-ai")
        #expect(report["app"] == "com.example.noai" && report["noAI"] == "true", "\(report)")
        #expect(report["touches"] == "0", "\(report)")
    }

    @Test(arguments: ["on-device-switch-on", "on-device-switch-on-unavailable"])
    func theSwitchShownWithAutocompleteOnDoesNotTouchTheModelEither(way: String) throws {
        let report = try Review076SecondPassChild.run(way)
        #expect(report["touches"] == "0", "\(report)")
    }
}
