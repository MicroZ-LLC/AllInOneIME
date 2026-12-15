import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// Follow-up C of 0.7.8's freeze audit (the review of #313): clipboard history's filter in ⌃V's panel. In a longer history
/// (not `ClipboardFilter.filtersAtOnce`) the rows a filter keeps are found off the session's thread; ⏎ pressed while they
/// are on their way puts the first of them in once they come (`putOnFound`). A key after that ⏎ which can't be held for
/// them (⏎ again, ⌫, an arrow) waited for them on the session's thread, the Mac's main one, for up to
/// `ClipboardFilter.Index.waitLimit` (half a second: `clipboardFoundNow`, `rowsNow`), and typing in every app stood still
/// meanwhile. Such a key must be answered at once, never waiting for the search: the ⏎ whose rows aren't in yet goes as
/// "not found in time" goes (`clipboardNotFoundInTime`), and the panel shows the rows the filter keeps once they are
/// ready, never "no match" for good.
///
/// The rows are made slow to find by AuditCReviewClipboardFilterTests' history (100 rows, 99 of them 100,000 characters of
/// Chinese, "memo 1" among them). In it every key that shows the panel costs its thread about 0.13 s of work on the Mac
/// mini (a debug build), whatever the search does, so what is bounded is the time the key's thread spends not working:
/// waiting for the search.
@Suite(.serialized)
struct FollowupCClipboardFilterNoWaitTests {
    /// A key that can't be held for ⏎'s rows, and what is typed before the ⏎: "memo 1" keeps the one row "memo 1";
    /// "memo 1x" keeps none, and ⌫ after it makes it "memo 1" again.
    enum Key: String, CaseIterable, Sendable {
        case down, enter, backspace

        var event: KeyEvent {
            switch self {
            case .down: FakeHost.down
            case .enter: FakeHost.enter
            case .backspace: KeyEvent(keyCode: VirtualKey.delete, characters: "\u{7F}")
            }
        }

        var typed: String { self == .backspace ? "memo 1x" : "memo 1" }
    }

    /// The longest a key's thread may wait (its time on the wall clock less its own work): well under the half second
    /// today's key waits, and well over what a thread that never waits loses to the machine's load.
    static let noWait: TimeInterval = 0.2

    /// "memo 1" (or "memo 1x") typed at once after ⌃V, ⏎ before its rows are in, then `key`, the rows still on their way:
    /// its thread waits for nothing (under `noWait`). Once they are in, the panel shows "memo 1" (or the ⏎ again has put
    /// it in).
    @Test(arguments: Key.allCases)
    func aKeyAfterEnterNeverWaitsForTheRows(_ key: Key) async throws {
        let texts = AuditCReviewClipboardFilterTests.texts()
        // How long the rows take to be found on this machine once each character's pinyin has been looked up (as the
        // panel's are, after a first search).
        let rows = texts.map { ClipboardHistoryField.Row.text($0, copiedAt: nil) }
        _ = await ClipboardFilter.Index(rows, language: "en").rows("memo 1")
        let started = Date()
        let found = await ClipboardFilter.Index(rows, language: "en").rows("memo 1")
        let takes = Date().timeIntervalSince(started)
        #expect(found == [2])

        let h = AuditCReviewClipboardFilterTests.host(texts)  // ⌃V pressed: the rows' search begins
        let opened = Date()
        try #require(h.session.clipboard.index != nil, "the history is filtered at once: not a longer one")
        h.type(key.typed)
        _ = h.press(FakeHost.enter)
        let typedIn = Date().timeIntervalSince(opened)
        // Still on their way at the key, for longer than a key may wait: or there is nothing to tell a wait by.
        try #require(takes - typedIn > Self.noWait + 0.1,
                     "the rows (found in \(takes) s) are about in by the key (typed in \(typedIn) s): nothing to wait for")
        let asked = Date()
        let working = Timing.cpuSeconds { _ = h.press(key.event) }.seconds
        let took = Date().timeIntervalSince(asked)
        #expect(took - working < Self.noWait, """
            \(key) after ⏎ waited \(String(format: "%.2f", took - working)) s on the session's thread for the rows \
            "\(key.typed)" keeps (the key took \(String(format: "%.2f", took)) s, \(String(format: "%.2f", working)) s \
            of it working; the rows take \(String(format: "%.2f", takes)) s to find): a key must never wait for the search
            """)

        let shown = h.settle(timeout: 2 * takes + 2) {
            h.panel.map { $0.rows.map(\.text) == ["memo 1"] } ?? (h.document == "memo 1")
        }
        #expect(shown, """
            once its rows could be found, the panel shows \
            \(h.panel.map { $0.rows.isEmpty ? "no match" : "\($0.rows.count) rows" } ?? "nothing") for \
            "\(h.panel?.input?.text ?? "")"; the field: "\(h.document.prefix(20))"
            """)
    }
}
