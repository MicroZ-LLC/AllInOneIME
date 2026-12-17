import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

@Suite(.serialized, FrontContextOn())
struct FrontContextChromePermissionAcceptanceTests {
    typealias Chrome = FrontContextAskRowsChromeAcceptanceTests
    typealias Rig = AskRowsRig

    /// Without Accessibility the Mac can't tell the field, and its installed reader factory returns nil.
    private func deniedField() async throws -> Rig.Field {
        try await Chrome.chromeField { host in
            host.cannotTellPasswordField = true
            host.session.services.frontContextAllowed = { false }
            host.session.services.frontContext = { _ in nil }
        }
    }

    @Test func plainAskLeadsAndReturnSendsOnce() async throws {
        let field = try await deniedField()
        Chrome.whatThePostSays.write(field)
        await field.wait(Rig.quiet)
        #expect(!Rig.everShownSecond(field), "\(Rig.shown(field))")
        #expect(Rig.plainIndex(field) == 0 && Rig.highlighted(field) == Rig.plain, "\(Rig.shown(field))")
        #expect(field.model.requests.isEmpty)
        field.press(FakeHost.enter)
        await field.settle { !field.model.requests.isEmpty || Rig.toldCantRead(field) }
        #expect(field.model.requests.count == 1)
        #expect(field.model.requests.first?.prompt.contains(Chrome.whatThePostSays.text) == true)
    }

    @Test(arguments: ["translate", "improve", "reply"])
    func pointerCommandSendsWithoutAnUnreadableWindowNotice(command: String) async throws {
        let field = try await deniedField()
        field.pick(command)
        field.write(pinyin: "zhege")
        await field.wait(Rig.quiet)
        let sent = await field.returnSends()
        #expect(sent?.prompt.contains("这个") == true)
        #expect(!field.noticesSaid.contains { $0.contains("Nothing readable in this window") })
    }
}
