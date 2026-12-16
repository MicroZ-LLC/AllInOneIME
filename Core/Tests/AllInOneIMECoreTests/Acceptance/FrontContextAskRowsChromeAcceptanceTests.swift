import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// The reproduction of the owner's bug of 2026-12-14, written from its text by a separate agent (AGENTS.md rules 11 and
// 20): in Google Chrome, in a forum's reply composer (a textarea in a web page), one @ then "这个帖子说了什么" listed only
// "Ask AI", "Translate" and "Improve": no "Ask AI · with what's in front", though "这个" points (so that row should lead),
// and the window was never asked for; the same in Slack works. Chrome builds its accessibility tree only when an
// assistive app asks, so with the tree asleep the shell can't tell whether the focused field is a password field: the
// stand-in host answers "can't tell" for every read of it (`FakeHost.cannotTellPasswordField`), as Chrome does then.
// Privacy holds still: a field told to be a password field, and secure input on, never offer the row nor ask the reader.
// Through a field's session with FrontContextAcceptanceTests' stand-ins, the panel read as FrontContextAskRowsRig.swift
// says (R1-R9). Other apps' "can't tell" is FrontContextAskRowsOwnerAcceptanceTests' and FrontContextAcceptanceTests'.

@Suite(.serialized, FrontContextOn())
struct FrontContextAskRowsChromeAcceptanceTests {
    typealias Rig = AskRowsRig
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Request = AskRowsRig.Request

    static let chrome = "com.google.Chrome"

    /// The owner's words after one @, typed as pinyin and Space (the stand-in engine is taught the phrase: `chromeField`).
    static let whatThePostSays = Request("", "这个帖子说了什么", pinyin: "zhegetiezishuoleshenme")

    /// What the shell reads in the forum's page once Chrome's tree is awake: the thread the reply is for, with a word
    /// only it has (`Suite.marker`), and the chip that names it.
    static let forumTitle = "Weekend ride: where do we meet?"
    static let forumPage = FrontContext(app: "Google Chrome", source: .page(PageContext(
        url: "https://forum.example.com/t/weekend-ride/42", title: forumTitle,
        visible: "\(forumTitle)\nAnn: We meet at the old bridge at 9 (\(Suite.marker)).\nBo: I'll bring coffee.")))
    static let forumChip = "Page: \(forumTitle)"

    /// A field in Chrome's page, what the shell tells of it set by `told` before it takes the focus, then the focus's
    /// answer handed over (what the shell tells of the field after the focus); the engine taught the owner's phrase.
    static func chromeField(_ told: @escaping (FakeHost) -> Void) async throws -> Field {
        let field = Field(Shell(Self.forumPage), app: Self.chrome, field: told)
        guard case let .engine(engine) = field.host.session.services.levelOne() else {
            try #require(Bool(false), "the session has no engine")
            return field
        }
        let fake = try #require(engine as? FakeEngine, "not the stand-in engine")
        fake.dictionary[Self.whatThePostSays.pinyin ?? ""] = [Self.whatThePostSays.text]
        await field.wait(0.2)
        return field
    }

    // MARK: - The bug: Chrome's tree asleep, the field can't be told

    /// One @ then "这个帖子说了什么" in a field the shell can't tell from a password field (Chrome's tree asleep), the
    /// switch on: after the typing pause the panel lists "Ask AI · with what's in front", first and highlighted (the text
    /// points), "Ask AI" second, its comment naming the page; the shell's reader was asked for Chrome, once, and nothing
    /// sent before a key. ⏎ then sends the request with the page's text, once.
    @Test func chrome_cantTellFieldOffersTheSecondRowFirstAndReadsThePage() async throws {
        let field = try await Self.chromeField { $0.cannotTellPasswordField = true }
        Self.whatThePostSays.write(field)
        #expect(field.host.composer.draft == "@这个帖子说了什么", "\(field.host.composer.draft)")
        let ready = await field.settle {
            Rig.secondIndex(field) == 0 && field.shell.reads == 1 && Rig.comment(field).contains(Self.forumChip)
        }
        #expect(ready, "after the pause: \(Rig.shown(field)); asked \(field.shell.asks), read \(field.shell.reads)")
        try #require(Rig.everShownSecond(field), "no \"\(Rig.second)\" row: \(Rig.shown(field))")
        #expect(Rig.secondIndex(field) == 0 && Rig.plainIndex(field) == 1, "\(Rig.shown(field))")
        #expect(Rig.highlighted(field) == Rig.second, "highlighted: \(Rig.shown(field))")
        #expect(field.shell.askedFor == [Self.chrome], "asked for: \(field.shell.askedFor)")
        #expect(field.model.requests.isEmpty, "sent before a key: \(Rig.prompts(field))")
        let sent = await field.returnSends()?.prompt
        #expect(sent?.contains(Suite.marker) == true, "the page's text didn't go: \(sent ?? "nothing sent")")
        #expect(sent?.contains("这个帖子说了什么") == true, "the request didn't go: \(sent ?? "nothing sent")")
        await field.wait(0.3)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests")
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times")
    }

    // MARK: - Privacy in Chrome (R10.5)

    static let barred = ["a password field", "secure input"]

    /// A field told to be a password field (secure input off), or secure input on in a field the shell can't tell: no
    /// second row, not even dimmed, and the reader never asked, past the pause and at the action key; nothing of the page
    /// sent.
    @Test(arguments: barred)
    func chrome_privacy_noSecondRowAndTheReaderNeverAsked(barred: String) async throws {
        let field = try await Self.chromeField { host in
            if barred == "a password field" { host.passwordField = true } else { host.cannotTellPasswordField = true }
        }
        if barred == "secure input" { field.secureInput.withLock { $0 = true } }
        Self.whatThePostSays.write(field)
        await field.wait(Rig.quiet)
        #expect(!Rig.everShownSecond(field), "\(barred): \(Rig.shown(field))")
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "\(barred): asked \(field.shell.asks), read \(field.shell.reads)")
        field.press(FakeHost.enter)
        await field.wait(Rig.quiet)
        #expect(field.shell.asks == 0 && field.shell.reads == 0, "\(barred), the key: asked \(field.shell.asks), read \(field.shell.reads)")
        #expect(!Rig.sentTheWindow(field), "\(barred): the page went: \(Rig.prompts(field))")
        #expect(!Rig.everShownSecond(field), "\(barred): \(Rig.shown(field))")
    }
}
