import AllInOneIMEMac
import Foundation
import Testing

struct CommitWayTests {
    static func way(_ text: String, in app: PlacingApp, byKey: Bool = false, historyRow: Bool = false, movesCaret: Bool = false,
                    over: NSRange? = nil, after: NSRange? = nil, secure: Bool = false) -> CommitWay {
        Commit(text: text, isByKey: byKey, isHistoryRow: historyRow, movesCaret: movesCaret)
            .way(in: app, pastedOver: { over }, untoldSelectionEnd: { after }, isSecure: { secure })
    }

    @Test func whatIsSelectedComesFirst() {
        let (over, after) = (NSRange(location: 3, length: 4), NSRange(location: 7, length: 0))
        #expect(Self.way("two words", in: .pageEditor, over: over, after: after) == .over(over))
        #expect(Self.way("two words", in: .pageEditor, after: after) == .afterSelection(after))
    }

    @Test func onlyACodeEditorThatIsAPageTakesOneChange() {
        #expect(Self.way("two words", in: .pageEditor) == .asOneChange)
        #expect(Self.way("word", in: .pageEditor) == .inserted(caretFollowsLines: false))
        #expect(Self.way("word", in: .pageEditor, historyRow: true) == .asOneChange)
        #expect(Self.way("one\ntwo", in: .pageEditor) == .inserted(caretFollowsLines: false))
        #expect(Self.way("two words", in: .nativeEditor) == .inserted(caretFollowsLines: false))
    }

    @Test func oneCharacterIsMarkedDuringAKey() {
        #expect(Self.way("x", in: .page, byKey: true) == .marked)
        #expect(Self.way("x", in: .page) == .inserted(caretFollowsLines: false))
        #expect(Self.way("xy", in: .page, byKey: true) == .inserted(caretFollowsLines: false))
    }

    @Test func theCaretFollowsLinesInAPageOnly() {
        #expect(Self.way("one\ntwo", in: .page) == .inserted(caretFollowsLines: true))
        #expect(Self.way("one\ntwo", in: .page, movesCaret: true) == .inserted(caretFollowsLines: false))
        #expect(Self.way("one\ntwo", in: .page, secure: true) == .inserted(caretFollowsLines: false))
        for app in [PlacingApp.native, .nativeEditor, .pageTellingNoField, .pageTerminal, .terminal] {
            #expect(Self.way("one\ntwo", in: app) == .inserted(caretFollowsLines: false))
        }
    }
}
