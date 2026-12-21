import Foundation
import Testing

@Suite("When autocomplete may ask the on-device model", .serialized)
struct OnDeviceModelAskControllerTests {
    static let apps: [(way: String, app: String, may: Bool)] = [
        ("may-ask-own-off", "com.example.off", false),
        ("may-ask-own-on", "com.example.on", true),
        ("may-ask-no-ai", "com.example.noai", false),
        ("may-ask-code-editor", "com.microsoft.VSCode", false),
        ("may-ask-code-editor-own-on", "com.microsoft.VSCode", true),
        ("may-ask-global-on", "com.example.plain", true),
        ("may-ask-global-off", "com.example.plain", false),
    ]

    @Test(arguments: apps)
    func theModelMayBeAskedWhereAutocompleteIsOnInTheActiveApp(way: String, app: String, may: Bool) throws {
        let report = try Review076SecondPassChild.run(way)
        #expect(report["app"] == app, "\(report)")
        #expect(report["mayAsk"] == "\(may)", "\(report)")
    }

    @Test(arguments: [("lacks-model-cli-available", false), ("lacks-model-cli-unavailable", true)])
    func aCLIWithOnlyTheOnDeviceModelLacksItWhenItIsNotAvailable(way: String, lacks: Bool) throws {
        let report = try Review076SecondPassChild.run(way)
        #expect(report["lookedUp"] == "true", "\(report)")
        #expect(report["lacks"] == "\(lacks)", "\(report)")
    }

    @Test(arguments: ["lacks-model-own-apple", "lacks-model-own-cloud"])
    func anOwnProviderLacksNoModelAndNothingIsAsked(way: String) throws {
        let report = try Review076SecondPassChild.run(way)
        #expect(report["lacks"] == "false" && report["asked"] == "0", "\(report)")
    }
}
