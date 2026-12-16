import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// Follow-up of the front context review, 0.7.8 (owner decisions, 2026-12-15), item F4, written from the finding's text
// by a separate agent (AGENTS.md rule 11). The bug: in Chrome, one @ (the "@" key) on a selection reads nothing when the
// field's password check answers unknown (Chrome's tree asleep: `FakeHost.cannotTellPasswordField`), the same cause as
// the window read of #319, which wakes the tree and confirms the focused element is no password field before reading.
// Wanted: in a Chromium browser (`com.google.Chrome`), secure input off, the password check unknown, the field telling
// no selection with the key but that one may follow (`FieldContext.selectionFollows`), "@" asks the shell for the
// selection after the key (`SessionOutput.readSelection`) and takes the selection it answers: the draft works on it
// (`@translate` on it sends the selected text). Unchanged: a field told to be a password field, secure input on, and a
// non-Chromium app whose check is unknown ("com.example.editor") read no selection. The shell's part (waking the page,
// confirming no password field before reading) is FollowUpFront078SourceOrderTests'. Through FrontContextAcceptanceTests'
// stand-ins; the host answers a selection read after the key with the field's selection (`FakeHost`'s `.readSelection`).

@Suite(.serialized, FrontContextOn())
struct FollowUpFront078ChromeSelectionAcceptanceTests {
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell

    static let chrome = "com.google.Chrome"
    static let selected = "The board meets on Thursday."

    /// A field of `app` with `selected` selected, told by `told` before the focus, typed in English; the focus's answer
    /// handed over.
    static func field(app: String, _ told: @escaping (FakeHost) -> Void) async -> Field {
        let field = Field(Shell(nil), app: app, english: true, selected: Self.selected, field: told)
        await field.wait(0.2)
        return field
    }

    /// "@" as Chrome's field tells it with the key: no selection, but one may follow (read after the key).
    static func at(_ field: Field) {
        var told = field.host.context
        told.selection = nil
        told.selectionFollows = true
        field.host.press(FakeHost.at, with: told)
    }

    /// Whether any request the model got carries the selected text.
    static func sentTheSelection(_ field: Field) -> Bool {
        field.model.requests.contains { YourNameAcceptanceTests.texts($0).contains { $0.contains(Self.selected) } }
    }

    // MARK: - Chrome, its password check unknown: the selection read after the key

    @Test func chromeWithItsCheckUnknownReadsTheSelectionAfterTheKey() async throws {
        let field = await Self.field(app: Self.chrome) { $0.cannotTellPasswordField = true }
        Self.at(field)
        #expect(field.host.session.passwordField == .unknown, "the premise: \(String(describing: field.host.session.passwordField))")
        #expect(field.host.selectionReads.count == 1, "the selection wasn't asked for after the key: \(field.host.selectionReads)")
        try #require(await field.settle(5) { field.host.composer.selection != nil },
                     "no selection taken: draft \(field.host.composer.draft)")
        #expect(field.host.composer.selection?.text == Self.selected, "\(String(describing: field.host.composer.selection?.text))")
        field.type("translate")
        field.press(FakeHost.tab)
        #expect(field.host.composer.draft == "@translate ", "\(field.host.composer.draft)")
        let sent = await field.returnSends()
        #expect(sent != nil, "@translate on the selection sent nothing: \(field.noticesSaid)")
        #expect(Self.sentTheSelection(field), "the selected text didn't go: \(YourNameAcceptanceTests.shown(sent))")
    }

    // MARK: - Unchanged: no selection read

    enum Barred: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case passwordField = "Chrome, a field told to be a password field"
        case secureInput = "Chrome, its check unknown, secure input on"
        case otherApp = "an editor (not Chromium), its check unknown"
        var testDescription: String { rawValue }
    }

    @Test(arguments: Barred.allCases)
    func noSelectionReadWhereItMayNotBe(barred: Barred) async {
        let field = await Self.field(app: barred == .otherApp ? Suite.editor : Self.chrome) { host in
            if barred == .passwordField { host.passwordField = true } else { host.cannotTellPasswordField = true }
        }
        if barred == .secureInput { field.secureInput.withLock { $0 = true } }
        Self.at(field)
        await field.wait(0.5)
        #expect(field.host.selectionReads.isEmpty, "\(barred): the selection was asked for: \(field.host.selectionReads)")
        #expect(field.host.composer.selection == nil, "\(barred): a selection taken: \(String(describing: field.host.composer.selection?.text))")
        field.type("translate")
        field.press(FakeHost.tab)
        _ = await field.returnSends(timeout: 1)
        await field.wait(0.3)
        #expect(!Self.sentTheSelection(field), "\(barred): the selected text went: \(field.model.requests.map(\.prompt))")
    }
}
