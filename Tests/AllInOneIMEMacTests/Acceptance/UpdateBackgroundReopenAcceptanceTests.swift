import Foundation
import Testing

struct UpdateBackgroundReopenAcceptanceTests {
    static let app = URL(fileURLWithPath: "/test/Input Methods/AllInOneIME.app")

    @Test(arguments: [true, false])
    func withoutTheSettingsWindowTheAppIsOpenedInTheBackground(newInstance: Bool) throws {
        let arguments = UpdateRelaunch.openArguments(Self.app, newInstance: newInstance, settings: false)
        let (background, path) = (try #require(arguments.firstIndex(of: "-g")), try #require(arguments.firstIndex(of: Self.app.path)))
        #expect(background < path, "open takes its options before the app: \(arguments)")
        #expect(arguments.contains("-n") == newInstance && !arguments.contains("--settings"))
    }

    @Test(arguments: [true, false])
    func withTheSettingsWindowItComesToTheFront(newInstance: Bool) {
        let arguments = UpdateRelaunch.openArguments(Self.app, newInstance: newInstance, settings: true)
        #expect(!arguments.contains("-g") && arguments.contains("-n") == newInstance, "\(arguments)")
        #expect(arguments.suffix(3) == [Self.app.path, "--args", "--settings"])
    }
}
