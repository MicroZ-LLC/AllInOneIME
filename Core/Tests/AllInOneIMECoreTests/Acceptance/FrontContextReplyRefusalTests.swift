import AllInOneIMETestSupport
import Testing
@testable import AllInOneIMECore

@Suite(FrontContextOn())
struct FrontContextReplyRefusalTests {
    /// Return while Chrome's window is being read. The focus moves, so that read refuses.
    /// A separate page read would now pick up a different page, never shown on the draft.
    @Test func heldReplyDoesNotReadAnotherPageAfterRefusal() async throws {
        typealias Rig = FrontContextAcceptanceTests
        let shell = Rig.Shell(nil, held: true)
        defer { shell.letGo() }
        let pageReads = Locked(initialState: 0)
        let field = Rig.Field(shell, app: "com.google.Chrome") { host in
            host.session.services.frontContext = { app in
                let read = shell.reader(for: app)
                return { @Sendable in
                    _ = read?()
                    throw FrontContextRefusal.privateField
                }
            }
            host.session.services.page = { _ in
                PageSource(wake: {}, release: {}, reader: {
                    { @Sendable in
                        pageReads.withLock { $0 += 1 }
                        return PageContext(url: "https://example.com/other", title: "Other page", visible: Rig.marker)
                    }
                })
            }
        }
        field.pick("reply")
        field.write(pinyin: "zhegezenmehui")
        try #require(await field.settle { shell.reads == 1 && field.host.composer.readingFrontContext })
        field.press(FakeHost.enter)
        try #require(field.host.composer.startsWhenFrontRead)
        shell.letGo()
        try #require(await field.settle { !field.host.composer.startsWhenFrontRead })
        await field.settle(AskRowsRig.quiet) { !field.model.requests.isEmpty }
        #expect(pageReads.withLock { $0 } == 0)
        #expect(!AskRowsRig.sentTheWindow(field))
    }
}
