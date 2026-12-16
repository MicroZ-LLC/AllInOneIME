import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Acceptance tests for the `@reply` fix (0.7.8 RC, point 1 of 4), written from the spec by a separate agent (AGENTS.md
// rule 11), with FrontContextAcceptanceTests' stand-ins (its `Field`, `Shell` and `marker`). `@reply` in an Electron app
// (Slack): the shell wakes that app's accessibility tree for its read of the window (`SessionServices.wakesTree`), and
// that read checks the focused element itself and refuses in a password field. So a field whose ordinary password check
// can't tell (answers unknown, secure input off) still has its window asked for there, as in a Chromium browser; the
// chip names it before anything of it is sent. Elsewhere (the tree not woken), a field not told apart is never read.
//
// How the spec's words are read:
//  - "The window is asked for": the shell's reader ran (`Shell.reads`); "never called": not asked, not read.
//  - "Its chip shows": the composer's attachment was the window, read (`Composer.Attachment.front(.ready)`).
//  - "The next ⏎ sends": ⏎ once; if nothing went and the draft is still there (the key brought the chip), ⏎ again.
//  - "Sends nothing of the window": no request the AI got carries `marker`.

/// What the four `@reply` fix suites share.
enum ReplyFixRig {
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell

    static let slack = Suite.slackApp
    static let chrome = "com.google.Chrome"
    static let editor = Suite.editor
    /// How long "never read", "nothing sent" wait: past the typing pause and a read.
    static let quiet: TimeInterval = 0.8

    /// What is typed after "@reply ": in English with the input on English, or in Chinese as pinyin.
    struct Typed: Sendable, CustomTestStringConvertible {
        var english: Bool
        var text: String
        var pinyin: String?
        var testDescription: String { text }

        static let englishWords = Typed(english: true, text: "decline politely", pinyin: nil)
        static let chineseWords = Typed(english: false, text: "这个怎么回", pinyin: "zhegezenmehui")
        static let both = [englishWords, chineseWords]
    }

    /// "@reply " picked from the list, then `typed`.
    static func write(_ typed: Typed, in field: Field) {
        field.pick("reply")
        if let pinyin = typed.pinyin {
            field.write(pinyin: pinyin)
        } else {
            field.type(typed.text)
        }
    }

    /// Whether the composer's attachment is the window, read (its chip up).
    static func chipUp(_ field: Field) -> Bool {
        if case .front(.ready)? = field.host.composer.attachment { return true }
        return false
    }

    static func prompts(_ field: Field) -> [String] { field.model.requests.map(\.prompt) }

    /// Whether any request the AI got carries the window's text (`Suite.marker`).
    static func sentTheWindow(_ field: Field) -> Bool { prompts(field).contains { $0.contains(Suite.marker) } }

    /// ⏎; if nothing went within `quiet` and the draft is still there, ⏎ again; then a request waited for (true: one came
    /// within `timeout`).
    @discardableResult
    static func returnAndAgain(_ field: Field, timeout: TimeInterval = Suite.patience) async -> Bool {
        field.press(FakeHost.enter)
        await field.settle(quiet) { !field.model.requests.isEmpty }
        if field.model.requests.isEmpty, !field.host.composer.draft.isEmpty { field.press(FakeHost.enter) }
        return await field.settle(timeout) { !field.model.requests.isEmpty }
    }

    /// Every notice the session told so far: alone, on a panel (its detail or status), or as `Field.noticesSaid` read them.
    static func noticesTold(_ field: Field) -> [String] {
        let outputs = field.host.outputs.flatMap { output -> [String] in
            switch output {
            case let .notice(text): return [text]
            case let .panel(model?): return [model.detail ?? "", Suite.text(of: model)]
            default: return []
            }
        }
        return outputs + field.noticesSaid + [field.host.noticeAlone ?? "", field.host.session.notice ?? ""]
    }
}

@Suite(.serialized, FrontContextOn())
struct ReplyReadElectronAcceptanceTests {
    typealias Rig = ReplyFixRig

    /// A Slack field whose password check answers unknown, secure input off, Accessibility allowed; the shell wakes
    /// Slack's tree for its read (`wakes`), and its reader answers as `shell` says, or `reader` instead.
    private func slackField(_ shell: Rig.Shell, english: Bool, wakes: Bool = true, app: String = Rig.slack,
                            reader: ((Rig.Shell) -> (String?) -> (@Sendable () throws -> FrontContext?)?)? = nil) -> Rig.Field {
        Rig.Field(shell, app: app, english: english) { host in
            host.cannotTellPasswordField = true
            host.session.services.frontContextAllowed = { true }
            host.session.services.wakesTree = { wakes && $0 == Rig.slack }
            if let reader { host.session.services.frontContext = reader(shell) }
        }
    }

    /// A reader that runs the shell's (counted) and then refuses: a password field, told by the read itself.
    private static func refusesPassword(_ shell: Rig.Shell) -> (String?) -> (@Sendable () throws -> FrontContext?)? {
        { app in
            let read = shell.reader(for: app)
            return { @Sendable in
                _ = read?()
                throw FrontContextRefusal.passwordField
            }
        }
    }

    /// "@reply 婉拒"-like text in Slack, the password check unknown: the window is read, its chip shows before anything of
    /// it goes, and the ⏎ that sends carries the conversation.
    @Test(arguments: Rig.Typed.both)
    func passwordUnknownStillReadsTheConversation(typed: Rig.Typed) async throws {
        let shell = Rig.Shell(Rig.Suite.conversation)
        let field = slackField(shell, english: typed.english)
        Rig.write(typed, in: field)
        #expect(field.host.composer.draft == "@reply " + typed.text, "\(field.host.composer.draft)")
        #expect(field.host.session.passwordField == .unknown, "the password check: \(String(describing: field.host.session.passwordField))")
        #expect(field.host.session.secureInputActive() == false)
        field.press(FakeHost.enter)
        // The chip seen before anything of the window went, or the request with it (read while typing).
        var chipSeen = false
        await field.settle {
            if Rig.chipUp(field) { chipSeen = true }
            return chipSeen || !field.model.requests.isEmpty
        }
        #expect(shell.reads == 1, "the window was read \(shell.reads) times (asked \(shell.asks))")
        #expect(shell.askedFor.allSatisfy { $0 == Rig.slack }, "\(shell.askedFor)")
        let sentBeforeChip = !chipSeen && !field.model.requests.isEmpty
        #expect(!sentBeforeChip || !Rig.sentTheWindow(field), "the window went before its chip showed: \(Rig.prompts(field))")
        #expect(chipSeen || Rig.chipUp(field), "no chip: attachment \(String(describing: field.host.composer.attachment))")
        if field.model.requests.isEmpty { field.press(FakeHost.enter) }
        await field.settle { !field.model.requests.isEmpty }
        let sent = Rig.prompts(field).first ?? ""
        #expect(sent.contains(Rig.Suite.marker), "the conversation didn't go: \(sent.isEmpty ? "nothing sent" : sent)")
        #expect(sent.contains(typed.text), "the typed words didn't go: \(sent)")
        await field.wait(0.3)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
    }

    /// The same field when the read refuses (the focused element is a password field): nothing of the window goes.
    @Test(arguments: Rig.Typed.both)
    func passwordFieldToldByTheReadSendsNothingOfTheWindow(typed: Rig.Typed) async {
        let shell = Rig.Shell(Rig.Suite.conversation)
        let field = slackField(shell, english: typed.english, reader: Self.refusesPassword(_:))
        Rig.write(typed, in: field)
        field.press(FakeHost.enter)
        await field.settle { shell.reads == 1 }
        await field.wait(Rig.quiet)
        if field.model.requests.isEmpty, !field.host.composer.draft.isEmpty { field.press(FakeHost.enter) }
        await field.wait(Rig.quiet)
        #expect(shell.reads == 1, "the window was read \(shell.reads) times: the read itself tells the field")
        #expect(!Rig.sentTheWindow(field), "the window went from a password field: \(Rig.prompts(field))")
        #expect(!Rig.chipUp(field), "a chip from a password field: \(String(describing: field.host.composer.attachment))")
    }

    /// Slack with its tree not woken (`wakesTree` false), the password check unknown: the window is never asked for.
    @Test func treeNotWokenNeverReads() async {
        let shell = Rig.Shell(Rig.Suite.conversation)
        let field = slackField(shell, english: true, wakes: false)
        Rig.write(.englishWords, in: field)
        await Rig.returnAndAgain(field, timeout: Rig.quiet)
        await field.wait(Rig.quiet)
        #expect(shell.asks == 0 && shell.reads == 0, "asked \(shell.asks), read \(shell.reads)")
        #expect(!Rig.sentTheWindow(field), "\(Rig.prompts(field))")
    }

    /// An ordinary app (neither Electron nor Chromium), the password check unknown, Slack's tree woken: never asked for.
    @Test func ordinaryAppNeverReads() async {
        let shell = Rig.Shell(Rig.Suite.conversation)
        let field = slackField(shell, english: true, app: Rig.editor)
        Rig.write(.englishWords, in: field)
        await Rig.returnAndAgain(field, timeout: Rig.quiet)
        await field.wait(Rig.quiet)
        #expect(shell.asks == 0 && shell.reads == 0, "asked \(shell.asks), read \(shell.reads)")
        #expect(!Rig.sentTheWindow(field), "\(Rig.prompts(field))")
    }
}
