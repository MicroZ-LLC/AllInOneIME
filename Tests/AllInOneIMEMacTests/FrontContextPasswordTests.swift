import AllInOneIMECore
@testable import AllInOneIMEMac
import ApplicationServices
import Foundation
import Testing

/// A Chromium browser can report a container while its page tree is waking. The field the page reader
/// then finds can be a password field even though the container passed the first check.
struct FrontContextPasswordTests {
    @Test(arguments: ["com.google.Chrome", "com.microsoft.edgemac", "com.brave.Browser", "company.thebrowser.Browser"])
    func passwordRefusalNeverReadsTheWindow(app: String) throws {
        let container = FrontWindowNodes.isPassword(role: (.success, kAXGroupRole as CFString), subrole: (.noValue, nil))
        try #require(container == false)
        let password = FrontWindowNodes.isPassword(role: (.success, kAXTextFieldRole as CFString),
                                                   subrole: (.success, kAXSecureTextFieldSubrole as CFString))
        try #require(password == true)
        // PageContextReader returns nil for this focus. Even the window's non-password text must stay unread.
        var windowReads = 0
        let context = FrontContextWays.context(app: app, name: "Browser", read: nil, mayReadWindow: { password == false }) {
            windowReads += 1
            return .window(title: "Sign in", lines: ["Account name"])
        }
        #expect(windowReads == 0)
        #expect(context == nil)
    }

    /// A blank, unscoped page normally falls back to the window. Secure input turning on during the read stops it.
    @Test(arguments: [false, true]) func secureInputDuringWake(secureInput: Bool) {
        let blank = PageContext(url: "https://example.com", title: "Blank")
        let window = FrontContext.Source.window(title: "Browser", lines: ["Window text"])
        var windowReads = 0
        let context = FrontContextWays.context(app: "com.google.Chrome", name: "Browser", read: .page(blank),
                                               mayReadWindow: { !secureInput }) {
            windowReads += 1
            return window
        }
        #expect(windowReads == (secureInput ? 0 : 1))
        #expect(context?.source == (secureInput ? nil : window))
    }
}
