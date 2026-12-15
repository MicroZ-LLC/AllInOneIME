import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

@Suite(FrontContextOn())
struct FrontContextBeforeFocusAcceptanceTests {
    /// PR #319: Chrome's keys arrive before its focus. The typing pause must ask for Chrome's window,
    /// even though the last focus the session was told about belonged to the editor.
    @Test func pauseReadsOnlyTheBrowserThatReceivedTheKeys() async throws {
        typealias Rig = FrontContextAcceptanceTests
        let chrome = "com.google.Chrome"
        let field = Rig.Field(Rig.Shell(FrontContextAskRowsChromeAcceptanceTests.forumPage), app: Rig.editor)
        let host = field.host
        host.app = chrome
        host.cannotTellPasswordField = true
        var context = host.context
        context.field = FieldInfo(app: chrome)
        host.press(FakeHost.at, with: context)
        for letter in "zongjiezhege" {
            host.press(KeyEvent(keyCode: 0, characters: String(letter)), with: context)
        }
        host.press(FakeHost.space, with: context)
        try #require(host.composer.draft == "@总结这个")
        #expect(await field.settle { field.shell.reads == 1 })
        #expect(field.shell.askedFor == [chrome])
    }
}
