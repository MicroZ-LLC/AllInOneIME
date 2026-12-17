import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// The session's half of 0.7.9 R6 (SPEC "Addendum"), written from the spec by an author other than the implementation's
// (AGENTS.md rule 11): the session asks the shell for the window where the field's password state could not be told
// only where the shell says its read wakes the app's tree and tells the focused element itself
// (`SessionServices.wakesTree`), or the field is a Chromium browser's (as before). The Mac answers yes for a web view
// host (Microsoft Teams) as for an Electron app whose tree is woken; no for every other app.
//
// What ReplyReadElectronAcceptanceTests already covers (Slack): an unknown password state read where the tree is woken,
// a read that refuses a password field sends nothing, not read where the tree isn't woken, not read in an ordinary app
// while another app's tree is woken. Added here: the same through `@reply` for a web view host's app id, and the gate
// itself (`InputSession.frontMayBeRead`, `readTellsField`) across the cases the spec names: the field's app, a Chromium
// browser, secure input, a field told to be a password field, a terminal.
//
// Assumptions: "the window is asked for" is `frontMayBeRead()` true (the composer may ask: `Composer.readsFrontContext`)
// and, end to end, the shell's reader asked and run; the web view host is named by Teams's bundle id, the only one the
// spec measured. The Mac half (which apps the Mac's service names) is not tested here.
@Suite(.serialized, FrontContextOn())
struct WebViewApps079WakesTreeAcceptanceTests {
    typealias Rig = ReplyFixRig

    static let teams = "com.microsoft.teams2"
    static let chrome = "com.google.Chrome"
    static let editor = "com.example.editor"

    /// A field of `app` whose password check answers unknown (told so, as the Mac does without Accessibility's answer);
    /// the shell says its read wakes the trees of `wakes`; secure input as `secure`; a terminal as `terminal`. The apps
    /// `wakesTree` was asked about are kept in `asked`.
    final class Gate {
        let host: FakeHost
        var asked: [String?] = []
        let secure: Bool

        init(app: String, wakes: Set<String>, secure: Bool = false, terminal: Bool = false) {
            self.secure = secure
            var services = SessionServices(loadSettings: { Config.default })
            services.frontContextAllowed = { true }
            services.secureInputActive = { secure }
            host = FakeHost(services: services)
            host.app = app
            host.terminal = terminal
            host.cannotTellPasswordField = true
            host.focus()
            host.session.services.wakesTree = { [weak self] app in
                self?.asked.append(app)
                return app.map(wakes.contains) ?? false
            }
            host.send(.passwordField(nil, focus: host.session.fieldSession))
        }

        var mayBeRead: Bool { host.session.frontMayBeRead() }
    }

    /// The password state unknown, secure input off: the window may be asked for in the app whose tree the shell wakes
    /// (Teams), and in a Chromium browser whatever the service says; not in Teams where the service says no, nor in an
    /// ordinary app while Teams's tree is the one woken.
    @Test func theWindowIsAskedForOnlyWhereTheReadTellsTheField() throws {
        let cases: [(app: String, wakes: Set<String>, read: Bool)] = [
            (Self.teams, [Self.teams], true),
            (Self.teams, [], false),
            (Self.editor, [Self.teams], false),
            (Self.editor, [], false),
            (Self.chrome, [], true),
        ]
        for (app, wakes, read) in cases {
            let gate = Gate(app: app, wakes: wakes)
            try #require(gate.host.session.passwordField == .unknown, "\(app): \(String(describing: gate.host.session.passwordField))")
            #expect(gate.host.session.readTellsField == read, "\(app), wakes \(wakes): readTellsField")
            #expect(gate.mayBeRead == read, "\(app), wakes \(wakes): frontMayBeRead")
        }
    }

    /// The service is asked about the field's own app.
    @Test func theServiceIsAskedAboutTheFieldsApp() {
        for app in [Self.teams, Self.editor] {
            let gate = Gate(app: app, wakes: [Self.teams])
            _ = gate.mayBeRead
            #expect(gate.asked.allSatisfy { $0 == app }, "\(app): asked about \(gate.asked)")
        }
    }

    /// Where the tree is woken, every other guard holds: secure input on, a field told to be a password field, a terminal
    /// (its text stays here): the window is never asked for.
    @Test func everyOtherGuardHolds() {
        let secure = Gate(app: Self.teams, wakes: [Self.teams], secure: true)
        #expect(!secure.mayBeRead && !secure.host.session.readTellsField, "secure input")

        let password = Gate(app: Self.teams, wakes: [Self.teams])
        password.host.send(.passwordField(true, focus: password.host.session.fieldSession))
        #expect(!password.mayBeRead && !password.host.session.readTellsField, "a password field")

        let terminal = Gate(app: Self.teams, wakes: [Self.teams], terminal: true)
        #expect(!terminal.mayBeRead, "a terminal")
    }

    /// Told no password field, the window may be asked for whatever the service says (as before).
    @Test func aFieldToldNoPasswordFieldIsReadAsBefore() {
        for wakes in [Set<String>(), [Self.teams]] {
            let gate = Gate(app: Self.teams, wakes: wakes)
            gate.host.send(.passwordField(false, focus: gate.host.session.fieldSession))
            #expect(gate.mayBeRead, "wakes \(wakes)")
        }
    }

    // MARK: - End to end: `@reply` in a web view host

    private func teamsField(_ shell: Rig.Shell, wakes: Bool) -> Rig.Field {
        Rig.Field(shell, app: Self.teams, english: true) { host in
            host.cannotTellPasswordField = true
            host.session.services.frontContextAllowed = { true }
            host.session.services.wakesTree = { wakes && $0 == Self.teams }
        }
    }

    /// `@reply` with words in Teams, the password check unknown, its tree woken by the read: the window is read once, for
    /// Teams, and the request carries the conversation.
    @Test func replyInAWebViewHostReadsTheConversation() async {
        let shell = Rig.Shell(Rig.Suite.conversation)
        let field = teamsField(shell, wakes: true)
        Rig.write(.englishWords, in: field)
        #expect(field.host.session.passwordField == .unknown)
        await Rig.returnAndAgain(field)
        #expect(shell.reads == 1, "read \(shell.reads) times (asked \(shell.asks))")
        #expect(shell.askedFor.allSatisfy { $0 == Self.teams }, "\(shell.askedFor)")
        #expect(Rig.sentTheWindow(field), "the conversation didn't go: \(Rig.prompts(field))")
    }

    /// The same where the service says no for Teams: the window is never asked for.
    @Test func replyWhereTheTreeIsNotWokenNeverReads() async {
        let shell = Rig.Shell(Rig.Suite.conversation)
        let field = teamsField(shell, wakes: false)
        Rig.write(.englishWords, in: field)
        await Rig.returnAndAgain(field, timeout: Rig.quiet)
        await field.wait(Rig.quiet)
        #expect(shell.asks == 0 && shell.reads == 0, "asked \(shell.asks), read \(shell.reads)")
        #expect(!Rig.sentTheWindow(field), "\(Rig.prompts(field))")
    }
}
