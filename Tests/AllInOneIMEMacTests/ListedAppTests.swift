import AllInOneIMEMac
import Foundation
import Testing

struct ListedAppTests {
    @Test(arguments: ["/Applications/Slack.app", "/System/Library/CoreServices/Finder.app", "/Users/me/Applications/Notes Copy.app",
                      "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app",
                      "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app"])
    func anAppSomeoneOpensIsListed(_ path: String) {
        #expect(ListedApp.isApp(at: URL(fileURLWithPath: path)))
    }

    @Test(arguments: ["/System/Library/PrivateFrameworks/SafariPlatformSupport.framework/Versions/A/XPCServices/com.apple.SafariPlatformSupport.Helper.xpc",
                      "/System/Library/Frameworks/AppKit.framework/Versions/C/XPCServices/com.apple.appkit.xpc.openAndSavePanelService.xpc",
                      "/Applications/Slack.app/Contents/Frameworks/Slack Helper.app", "/usr/local/bin/child"])
    func aHelperIsNot(_ path: String) {
        #expect(!ListedApp.isApp(at: URL(fileURLWithPath: path)))
    }

    @Test func anAppThatIsGoneIsNot() { #expect(!ListedApp.isApp(at: nil)) }
}
