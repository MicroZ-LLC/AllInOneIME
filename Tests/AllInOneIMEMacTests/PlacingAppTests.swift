import AllInOneIMEMac
import Testing

struct PlacingAppTests {
    static let pages: Set<String> = ["com.google.Chrome", "com.tinyspeck.slackmacgap", "com.microsoft.VSCode", "com.tencent.xinWeChat", "co.zeit.hyper"]
    static let terminals: Set<String> = ["com.apple.Terminal", "co.zeit.hyper"]

    static func kind(_ app: String?) -> PlacingApp {
        PlacingApp(app: app, isTerminal: app.map(terminals.contains) ?? false) { $0.map(pages.contains) ?? false }
    }

    @Test(arguments: [("com.apple.TextEdit", PlacingApp.native), ("com.apple.dt.Xcode", .nativeEditor), ("com.google.Chrome", .page),
                      ("com.tinyspeck.slackmacgap", .page), ("com.microsoft.VSCode", .pageEditor), ("com.tencent.xinWeChat", .pageTellingNoField),
                      ("co.zeit.hyper", .pageTerminal), ("com.apple.Terminal", .terminal)])
    func eachAppIsOfOneKind(_ app: String, _ kind: PlacingApp) {
        #expect(Self.kind(app) == kind)
    }

    @Test func noAppIsNative() {
        #expect(Self.kind(nil) == .native)
    }
}
