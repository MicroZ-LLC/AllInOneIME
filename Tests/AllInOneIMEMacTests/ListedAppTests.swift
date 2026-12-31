import Testing

struct ListedAppTests {
    private static let child = RuleChild(program: #"""
        import AllInOneIMEMac
        import Foundation

        """# + RuleChild.reporting + #"""

        run([
            "app": { expect(ListedApp.isApp(at: URL(fileURLWithPath: $0)), "\($0) isn't listed") },
            "helper": { expect(!ListedApp.isApp(at: URL(fileURLWithPath: $0)), "\($0) is listed") },
            "gone": { _ in expect(!ListedApp.isApp(at: nil), "an app that is gone is listed") },
        ])
        """#)

    @Test(arguments: ["/Applications/Slack.app", "/System/Library/CoreServices/Finder.app", "/Users/me/Applications/Notes Copy.app",
                      "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app",
                      "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app"])
    func anAppSomeoneOpensIsListed(_ path: String) throws { try Self.child.holds("app", path) }

    @Test(arguments: ["/System/Library/PrivateFrameworks/SafariPlatformSupport.framework/Versions/A/XPCServices/com.apple.SafariPlatformSupport.Helper.xpc",
                      "/System/Library/Frameworks/AppKit.framework/Versions/C/XPCServices/com.apple.appkit.xpc.openAndSavePanelService.xpc",
                      "/Applications/Slack.app/Contents/Frameworks/Slack Helper.app", "/usr/local/bin/child"])
    func aHelperIsNot(_ path: String) throws { try Self.child.holds("helper", path) }

    @Test func anAppThatIsGoneIsNot() throws { try Self.child.holds("gone") }
}
