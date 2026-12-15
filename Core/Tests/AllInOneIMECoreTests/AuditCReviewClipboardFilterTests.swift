import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// The review of 0.7.8's freeze audit, part C (F7/H11): in a longer history (not `ClipboardFilter.filtersAtOnce`) the
/// rows a filter keeps are found off the session's thread, once what each row is found by is worked out (from when the
/// panel opens). ⏎ pressed before they are in waits for them (`putOnFound`); a key that can't be held for them (an arrow)
/// waits for them on the session's thread, at most `ClipboardFilter.Index.waitLimit` (`clipboardFoundNow`, `rowsNow`).
/// Where that wait runs out, the panel must not be left saying "no match" though rows match: once they can be found, it
/// shows the rows the filter keeps (or the ⏎ has put the first in: what becomes of the ⏎ isn't what is checked here).
///
/// The wait is made to run out by a history whose rows take longer to work out than it lasts: the most rows kept (100),
/// each 100,000 characters of Chinese (its text folded, its first 10,000 characters in pinyin). Every cooperative thread
/// taken (AuditCClipboardFilterTests' `Hog`) does it too where the tests run on the cooperative pool, but not as `make
/// test` runs them (`SWIFT_DEBUG_CONCURRENCY_ENABLE_COOPERATIVE_QUEUES=0`: GCD's global queues, 64 threads, more than
/// `Hog` takes), and taking all of those would hold up every other test running meanwhile.
@Suite(.serialized)
struct AuditCReviewClipboardFilterTests {
    /// 99 texts of 100,000 Chinese characters each, and "memo 1" third, newest first: "memo 1" keeps that one alone (a
    /// digit is in no pinyin).
    static func texts() -> [String] {
        let scalars = (0..<ClipboardHistoryItem.maxLength).compactMap { Unicode.Scalar(0x4E00 + ($0 * 7_919) % 20_000) }
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        let long = String(view)
        var texts = (0..<99).map { String(long.dropFirst($0) + long.prefix($0)) }
        texts.insert("memo 1", at: 2)
        return texts
    }

    /// A focused field, its history `texts` (all of them kept and shown: `clipboardHistoryLimit` 100), ⌃V pressed.
    static func host(_ texts: [String]) -> FakeHost {
        var config = Config.default
        config.clipboardHistoryLimit = 100
        let composer = Composer()
        composer.setInputMode(.english)
        let host = FakeHost(services: SessionServices(loadSettings: { [config] in config }), composer: composer)
        host.clipboardNow = Date(timeIntervalSince1970: 1_000_000)
        host.clipboardHistory = texts.enumerated().map { index, text in
            ClipboardHistoryItem(text: text, copiedAt: host.clipboardNow.addingTimeInterval(-Double(index + 1) * 60))
        }
        host.clipboard = .text(texts[0])
        host.keepClipboardHistory()
        host.focus()
        _ = host.press(FakeHost.controlV)
        return host
    }

    /// "memo 1" typed at once after ⌃V, ⏎ before its rows are in, then ↓: ↓'s wait for the rows runs out before they are
    /// worked out. Once they are, the panel shows "memo 1" (or the ⏎ has put it in), never "no match" for good.
    @Test func aWaitThatRanOutNeverLeavesThePanelOnNoMatch() async throws {
        let texts = Self.texts()
        // How long the rows take to be found on this machine (each Chinese character's pinyin looked up by now, as it
        // will be for the panel's): longer than ↓ waits, or nothing runs out.
        let rows = texts.map { ClipboardHistoryField.Row.text($0, copiedAt: nil) }
        let started = Date()
        let found = await ClipboardFilter.Index(rows, language: "en").rows("memo 1")
        let takes = Date().timeIntervalSince(started)
        #expect(found == [2])
        try #require(takes > ClipboardFilter.Index.waitLimit + 0.25,
                     "this machine finds the rows in \(takes) s, before ↓'s wait (\(ClipboardFilter.Index.waitLimit) s) runs out")

        let h = Self.host(texts)
        try #require(h.session.clipboard.index != nil, "the history is filtered at once: not a longer one")
        h.type("memo 1")
        _ = h.press(FakeHost.enter)
        let asked = Date()
        _ = h.press(FakeHost.down)
        let waited = Date().timeIntervalSince(asked)
        let rowsThen = h.panel?.rows.map(\.text)

        let recovered = h.settle(timeout: 2 * takes + 1) {
            h.panel.map { $0.rows.map(\.text) == ["memo 1"] } ?? (h.document == "memo 1")
        }
        #expect(recovered, """
            the panel left on \(h.panel.map { $0.rows.isEmpty ? "no match" : "\($0.rows.count) rows" } ?? "nothing") for \
            "\(h.panel?.input?.text ?? "")" once its rows could be found (in \(String(format: "%.2f", takes)) s; ↓ waited \
            \(String(format: "%.2f", waited)) s, the panel's rows then: \(rowsThen.map { "\($0.count)" } ?? "no panel"); \
            the field: "\(h.document.prefix(20))")
            """)
    }
}
