import Foundation
import Testing
@testable import AllInOneIMECore
import AllInOneIMETestSupport

// What the acceptance tests of the two ask rows (spec revision 10, 0.7.8: One @ with free text, and `@question`) share:
// the panel read by what it shows, the keys that pick a row, and the same keys where the feature can't act. Written from
// the spec by a separate agent (AGENTS.md rule 11), with FrontContextAcceptanceTests' stand-ins (the shell's reader
// counted and held at will, the on-device model keeping every request). How the spec's words are read:
//  R1. The rows by their visible text: "Ask AI", the plain row (the typed words only), and "Ask AI · with what's in
//      front", the second row; its comment, the words after its text: "Reading…" while its read hasn't finished, the
//      chip's words for what was read ("Notes: window text, 4 lines", "Page: <title> · this thread"), or "Can't read
//      this app". No symbol of the implementation names them.
//  R2. "Drawn dimmed": the row's kind is `PanelModel.Row.Kind.original`, the kind the panel already draws dimmed (one
//      @'s AI command where AI isn't used). One test checks it (FrontContextAskRowsAcceptanceTests); the others know the
//      dimmed row by its comment.
//  R3. "The panel's status line says": the line under the rows (`PanelModel.status`), or a notice the session says on
//      the panel (`PanelModel.detail`) or alone, where 0.7.7's hint for a window with nothing readable went. It is told
//      when one of the panels shown said it.
//  R4. "A typing pause": the session's own (`SessionServices.frontPause`, 0.5 s, real time), the mechanism 0.7.7's
//      pointer at the end of the text waits with: no key for that long. "Before the pause ended": keys with no wait.
//  R5. "Sends": a request reaches the AI (the model stand-in keeps each). "Sends nothing": none within `quiet`, a time
//      past the pause.
//  R6. "The usual order", "its usual place", "as before": the rows (by text) and the highlighted row the same keys give
//      where the privacy switch is off (no second row there, R10.5), and what ⏎ sends there; the second row taken out.
//  R7. "Read", "the window read on the device": the shell's reader ran (`Shell.reads`). "Asked": its reader was asked
//      for (`Shell.asks`). "Never read", "the reader never asked": neither.
//  R8. "Highlighted", "the highlight": the row the panel draws highlighted (`PanelModel.highlighted`), known by its text.
//  R9. "No chip before a pick" (revision 10's note 4): the window's chip words never show in the panel's header for One
//      @ or `@question`.
// Where a test needs the second row before anything else can be checked, it stops at once when the row isn't there
// (no waiting out the patience for what can't come).

enum AskRowsRig {
    typealias Suite = FrontContextAcceptanceTests
    typealias Field = FrontContextAcceptanceTests.Field
    typealias Shell = FrontContextAcceptanceTests.Shell
    typealias Follows = FrontContextFollowsTextAcceptanceTests
    typealias Request = FrontContextRevision5AcceptanceTests.Request

    static let plain = "Ask AI"
    static let second = "Ask AI · with what's in front"
    static let cantRead = "Can't read this app"
    static let reading = Suite.reading
    static let windowChip = Follows.windowChip
    /// A line of `Suite.window`'s text.
    static let windowLine = "Bread \(Suite.marker)"
    /// How long "nothing sent" and "never read" wait: past the typing pause and its read.
    static let quiet: TimeInterval = 0.8

    // MARK: - The rows

    static func texts(_ panel: PanelModel?) -> [String] { panel?.rows.map(\.text) ?? [] }
    static func texts(_ field: Field) -> [String] { texts(field.host.panel) }

    static func index(of text: String, in field: Field) -> Int? { field.host.panel?.rows.firstIndex { $0.text == text } }
    static func secondIndex(_ field: Field) -> Int? { index(of: second, in: field) }
    static func plainIndex(_ field: Field) -> Int? { index(of: plain, in: field) }

    static func secondRow(_ field: Field) -> PanelModel.Row? {
        guard let panel = field.host.panel, let index = secondIndex(field) else { return nil }
        return panel.rows[index]
    }

    /// The second row's comment ("" without one).
    static func comment(_ field: Field) -> String { secondRow(field)?.comment ?? "" }

    /// The highlighted row's text.
    static func highlighted(_ panel: PanelModel?) -> String? {
        guard let panel, let index = panel.highlighted, panel.rows.indices.contains(index) else { return nil }
        return panel.rows[index].text
    }

    static func highlighted(_ field: Field) -> String? { highlighted(field.host.panel) }

    static func withoutSecond(_ texts: [String]) -> [String] { texts.filter { $0 != second } }

    /// Every panel shown so far.
    static func panels(_ field: Field) -> [PanelModel] {
        field.host.outputs.compactMap { output -> PanelModel? in
            if case let .panel(model?) = output { return model }
            return nil
        }
    }

    /// Whether any panel shown so far had the second row.
    static func everShownSecond(_ field: Field) -> Bool { panels(field).contains { texts($0).contains(second) } }

    /// The rows as shown, for messages: "> " before the highlighted one, its comment after it.
    static func shown(_ field: Field) -> String {
        guard let panel = field.host.panel else { return "no panel" }
        return panel.rows.enumerated().map { index, row in
            (index == panel.highlighted ? "> " : "  ") + row.text + " | " + row.comment
        }.joined(separator: "; ")
    }

    /// Whether a header line shown so far carries `words` (R9).
    static func headerShown(_ field: Field, _ words: String) -> Bool {
        field.headersShown.contains { $0.contains(words) }
    }

    // MARK: - The status line (R3)

    static func statusLine(_ panel: PanelModel?) -> String {
        guard let panel else { return "" }
        let status: String
        switch panel.status {
        case .none: status = ""
        case let .loading(text), let .hint(text), let .error(text): status = text
        case let .list(text, items): status = ([text] + items).joined(separator: " ")
        }
        return [status, panel.detail ?? "", panel.note ?? ""].joined(separator: " ")
    }

    /// Whether the panel said that this app can't be read, and to take a screenshot and paste it.
    static func toldCantRead(_ field: Field) -> Bool {
        let lines = panels(field).map(statusLine) + field.noticesSaid + [field.host.noticeAlone ?? ""]
        return lines.contains { $0.contains(cantRead) && $0.localizedCaseInsensitiveContains("screenshot") }
    }

    // MARK: - Keys

    /// ↑ or ↓ from the highlighted row to row `target` (of those shown).
    static func move(_ field: Field, to target: Int) {
        let from = field.host.panel?.highlighted ?? 0
        for _ in 0..<abs(target - from) { field.press(target > from ? FakeHost.down : FakeHost.up) }
    }

    /// ⌥ and a digit (a US layout's characters), as the keys at the bottom of the panel say it picks a row by its number.
    static func optionDigit(_ digit: Int) -> KeyEvent {
        let codes: [UInt16] = [0x1D, 0x12, 0x13, 0x14, 0x15, 0x17, 0x16, 0x1A, 0x1C, 0x19]
        let characters = ["º", "¡", "™", "£", "¢", "∞", "§", "¶", "•", "ª"]
        return KeyEvent(keyCode: codes[digit], characters: characters[digit], charactersIgnoringModifiers: String(digit),
                        modifiers: .option)
    }

    /// The ways a row is picked (R10.3): the action key on it highlighted, Tab, a click, its number.
    enum Way: String, CaseIterable, Sendable, CustomTestStringConvertible {
        case enter = "⏎"
        case tab = "Tab"
        case click
        case digit = "⌥ and its number"
        var testDescription: String { rawValue }
    }

    /// Row `row` (of those shown) picked `way`.
    static func pick(_ field: Field, row: Int, by way: Way) {
        switch way {
        case .enter:
            move(field, to: row)
            field.press(FakeHost.enter)
        case .tab:
            move(field, to: row)
            field.press(FakeHost.tab)
        case .click: field.host.send(.pick(row))
        case .digit: field.press(optionDigit(row + 1))
        }
    }

    // MARK: - What was sent

    static func prompts(_ field: Field) -> [String] { field.model.requests.map(\.prompt) }

    /// Whether any request the AI got carries the window's text (`Suite.marker`, a word only the windows have).
    static func sentTheWindow(_ field: Field) -> Bool { prompts(field).contains { $0.contains(Suite.marker) } }

    /// The first request once one came (nil: none within `timeout`).
    static func sent(_ field: Field, timeout: TimeInterval = Suite.patience) async -> String? {
        await field.settle(timeout) { !field.model.requests.isEmpty }
        return field.model.requests.first?.prompt
    }

    /// Whether nothing reached the AI within `quiet`.
    static func sendsNothing(_ field: Field) async -> Bool {
        await field.wait(quiet)
        return field.model.requests.isEmpty
    }

    // MARK: - The same keys where the feature can't act (R6)

    struct Today {
        var rows: [String]
        var highlighted: String?
        var sent: String?
    }

    /// The field where the privacy switch is off and the shell has nothing.
    static func switchedOff(app: String = Suite.editor, english: Bool, uiLanguage: String = "en") -> Field {
        var config = Suite.config(switchOn: false)
        config.uiLanguage = uiLanguage
        return Field(Shell(nil), config: config, app: app, english: english)
    }

    /// `request` written where the switch is off, a pause: its rows, the highlighted one, and what ⏎ sends there (on the
    /// row `row` names, moved to with ↑↓; nil: the one highlighted).
    static func today(_ request: Request, app: String = Suite.editor, row: String? = nil) async -> Today {
        let field = switchedOff(app: app, english: request.english)
        request.write(field)
        await field.wait(quiet)
        let rows = texts(field), chosen = highlighted(field)
        if let row, let index = index(of: row, in: field) { move(field, to: index) }
        return Today(rows: rows, highlighted: chosen, sent: await field.returnSends()?.prompt)
    }

    // MARK: - What the tests expect again and again

    /// Text that doesn't point (R10.2): the window read on the device after the pause, once; the rows in their usual
    /// order with the second row right after the plain row, never first; the highlight where it is without the
    /// feature; ⏎ sends what it sends there, nothing of the window.
    static func expectUsualOrder(_ request: Request, app: String = Suite.editor,
                                 sourceLocation: SourceLocation = #_sourceLocation) async {
        let today = await Self.today(request, app: app)
        let field = Field(Shell(Suite.window), app: app, english: request.english)
        request.write(field)
        #expect(field.host.composer.draft == request.draft, "\(field.host.composer.draft)", sourceLocation: sourceLocation)
        guard let secondAt = secondIndex(field) else {
            Issue.record("no \"\(second)\" row: \(shown(field))", sourceLocation: sourceLocation)
            return
        }
        #expect(secondAt != 0 && secondAt == plainIndex(field).map { $0 + 1 }, "while typed: \(shown(field))", sourceLocation: sourceLocation)
        let read = await field.settle { field.shell.reads == 1 && comment(field).contains(windowChip) }
        #expect(read, "not read after the pause: read \(field.shell.reads); \(shown(field))", sourceLocation: sourceLocation)
        await field.wait(0.3)
        #expect(field.shell.asks == 1 && field.shell.reads == 1, "asked \(field.shell.asks), read \(field.shell.reads)",
                sourceLocation: sourceLocation)
        if request.command == "question" {
            // `@question` lists no row of its own without the feature: its two, the plain one first and highlighted.
            #expect(Array(texts(field).prefix(2)) == [plain, second], "\(shown(field))", sourceLocation: sourceLocation)
            #expect(highlighted(field) == plain, "highlighted: \(highlighted(field) ?? "none")", sourceLocation: sourceLocation)
        } else {
            #expect(withoutSecond(texts(field)) == today.rows, "now: \(texts(field)); usual: \(today.rows)", sourceLocation: sourceLocation)
            #expect(secondIndex(field) != 0 && secondIndex(field) == plainIndex(field).map { $0 + 1 }, "\(shown(field))",
                    sourceLocation: sourceLocation)
            #expect(highlighted(field) == today.highlighted, "highlighted: \(highlighted(field) ?? "none"); usual: \(today.highlighted ?? "none")",
                    sourceLocation: sourceLocation)
        }
        #expect(field.model.requests.isEmpty, "sent before a key: \(prompts(field))", sourceLocation: sourceLocation)
        #expect(!headerShown(field, windowChip), "a chip in the header: \(field.headersShown)", sourceLocation: sourceLocation)
        let sent = await field.returnSends()?.prompt
        #expect(sent != nil, "⏎ sent nothing: \(shown(field))", sourceLocation: sourceLocation)
        #expect(sent == today.sent, "now: \(sent ?? "nil"); usual: \(today.sent ?? "nil")", sourceLocation: sourceLocation)
        #expect(!sentTheWindow(field), "the window went: \(prompts(field))", sourceLocation: sourceLocation)
    }

    /// Text that points (R10.2): the second row first and highlighted, the plain row second, its comment naming what was
    /// read (`chip`); one ⏎ sends the request with the window's text (`line`), once. What was sent (nil: nothing).
    @discardableResult
    static func expectSecondFirstAndSent(_ request: Request, context: FrontContext = Suite.window, chip: String = windowChip,
                                         line: String = windowLine, app: String = Suite.editor,
                                         sourceLocation: SourceLocation = #_sourceLocation) async -> String? {
        let field = Field(Shell(context), app: app, english: request.english)
        request.write(field)
        #expect(field.host.composer.draft == request.draft, "\(field.host.composer.draft)", sourceLocation: sourceLocation)
        guard secondIndex(field) != nil else {
            Issue.record("no \"\(second)\" row: \(shown(field))", sourceLocation: sourceLocation)
            return nil
        }
        let ready = await field.settle { secondIndex(field) == 0 && field.shell.reads == 1 && comment(field).contains(chip) }
        #expect(ready, "read \(field.shell.reads): \(shown(field))", sourceLocation: sourceLocation)
        #expect(secondIndex(field) == 0 && plainIndex(field) == 1, "\(shown(field))", sourceLocation: sourceLocation)
        #expect(highlighted(field) == second, "highlighted: \(highlighted(field) ?? "none")", sourceLocation: sourceLocation)
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times", sourceLocation: sourceLocation)
        #expect(field.model.requests.isEmpty, "sent before a key: \(prompts(field))", sourceLocation: sourceLocation)
        #expect(!headerShown(field, chip), "a chip in the header: \(field.headersShown)", sourceLocation: sourceLocation)
        let sent = await field.returnSends()?.prompt
        #expect(sent?.contains(line) == true, "⏎ didn't send the window's text: \(sent ?? "nothing sent")", sourceLocation: sourceLocation)
        await field.wait(0.3)
        #expect(field.model.requests.count == 1, "\(field.model.requests.count) requests", sourceLocation: sourceLocation)
        #expect(field.shell.asks == 1, "asked \(field.shell.asks) times", sourceLocation: sourceLocation)
        return sent
    }
}
