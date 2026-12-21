import Foundation
import Testing

@Suite("The app leaves the on-device model alone when it isn't used", .serialized)
struct OnDeviceModelUntouchedControllerTests {
    @Test func theSwitchShownWithAutocompleteOffDoesNotTouchTheModel() throws {
        let report = try Review076SecondPassChild.run("on-device-switch-off")
        #expect(report["on"] == "false" && report["available"] == "true", "\(report)")
        #expect(report["model"]?.contains("Apple Intelligence") == true, "\(report)")
        #expect(report["touches"] == "0", "\(report)")
    }

    @Test func aCLIsFasterAILookedUpWithAutocompleteOffDoesNotTouchTheModel() throws {
        let report = try Review076SecondPassChild.run("on-device-look-up-off")
        #expect(report["touches"] == "0", "\(report)")
    }

    @Test func theInputMenuInANoAIAppDoesNotTouchTheModel() throws {
        let report = try Review076SecondPassChild.run("on-device-menu-no-ai")
        #expect(report["app"] == "com.example.noai" && report["noAI"] == "true", "\(report)")
        #expect(report["touches"] == "0", "\(report)")
    }

    @Test func theSwitchShownWithAutocompleteOnAsksTheModel() throws {
        let available = try Review076SecondPassChild.run("on-device-switch-on")
        let unavailable = try Review076SecondPassChild.run("on-device-switch-on-unavailable")
        #expect(available["touches"] != "0" && unavailable["touches"] != "0", "\(available) | \(unavailable)")
        #expect(available["model"]?.contains("not available") == false, "\(available)")
        #expect(unavailable["model"]?.contains("not available") == true, "\(unavailable)")
    }

    @Test func aCloudProvidersSwitchDoesNotTouchTheModel() throws {
        let report = try Review076SecondPassChild.run("on-device-switch-cloud")
        #expect(report["on"] == "true", "\(report)")
        #expect(report["model"]?.contains("Apple Intelligence") == false, "\(report)")
        #expect(report["touches"] == "0", "\(report)")
    }
}
