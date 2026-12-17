import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

/// Chrome tells no field until its tree wakes. The window reader then identifies a password field,
/// even though secure input is off and the ordinary per-key check still can't tell.
@Suite(.serialized, FrontContextOn())
struct ChromePasswordWakeAcceptanceTests {
    typealias Chrome = FrontContextAskRowsChromeAcceptanceTests

    private func sleepingField() -> AskRowsRig.Field {
        let shell = AskRowsRig.Shell(nil, held: true)
        return AskRowsRig.Field(shell, app: Chrome.chrome) { host in
            host.cannotTellPasswordField = true
            host.session.services.frontContext = { app in
                let read = shell.reader(for: app)
                return { @Sendable in
                    _ = read?()
                    throw FrontContextRefusal.passwordField
                }
            }
        }
    }

    @Test func returnWaitingForTranslateSendsNothing() async throws {
        let field = sleepingField()
        defer { field.shell.letGo() }
        field.pick("translate")
        field.write(pinyin: "zhege")
        try #require(await field.settle { field.shell.reads == 1 })
        try #require(field.host.composer.draft == "@translate 这个")
        try #require(field.host.session.passwordField == .unknown)
        field.press(FakeHost.enter)
        try #require(field.host.composer.startsWhenFrontRead)
        field.shell.letGo()
        await field.wait(AskRowsRig.quiet)
        #expect(field.host.session.passwordField == .yes)
        #expect(field.model.requests.isEmpty)
    }

    @Test(arguments: [false, true])
    func passwordAnswerOnlyRemovesAskInTheOriginalField(changeField: Bool) async throws {
        let field = sleepingField()
        defer { field.shell.letGo() }
        field.type("@")
        field.write(pinyin: "zongjiezhege")
        try #require(await field.settle { field.shell.reads == 1 })
        try #require(AskRowsRig.plainIndex(field) != nil)
        if changeField {
            field.host.send(.blur)
            field.host.focus()
            field.host.send(.passwordField(nil, focus: field.host.session.fieldSession))
        }
        field.shell.letGo()
        await field.wait(AskRowsRig.quiet)
        if changeField {
            #expect(field.host.session.passwordField == .unknown)
        } else {
            #expect(AskRowsRig.plainIndex(field) == nil)
            #expect(AskRowsRig.secondIndex(field) == nil)
        }
    }
}
