import AllInOneIMEMac
import Foundation
import Testing

struct ReplaceWayTests {
    static let range = NSRange(location: 3, length: 4)
    static let unknown = NSRange(location: NSNotFound, length: NSNotFound)

    static func way(_ text: String, at range: NSRange = range, byKey: Bool = true, marked: Bool = false, tellsNoField: Bool = false,
                    keysReach: Bool = false) -> ReplaceWay {
        Replacement(text: text, range: range, isByKey: byKey).way(isMarked: marked, tellsNoField: { tellsNoField }, keysReach: { keysReach })
    }

    @Test func aSelectionTheKeyMarkedIsSelectedAgainWhereKeysReach() {
        #expect(Self.way("result", marked: true, keysReach: true) == .selectedAgain)
        #expect(Self.way("", marked: true, keysReach: true) == .selectedAgain)
        #expect(Self.way("result", marked: true) == .markedAfter)
        #expect(Self.way("", marked: true) == .clearedAtCaret)
        #expect(Self.way("", byKey: false, marked: true) == .kept)
    }

    @Test func aKeyPutsAResultInOnceTheSelectionIsCleared() {
        #expect(Self.way("result") == .byKey(.clearedThenPut))
        #expect(Self.way("") == .byKey(.cleared))
        #expect(Self.way("x", at: Self.unknown) == .byKey(.marked))
        #expect(Self.way("result", at: Self.unknown) == .byKey(.inserted))
    }

    @Test func otherwiseTheFieldReplacesItself() {
        #expect(Self.way("result", byKey: false) == .inPlace)
        #expect(Self.way("result", tellsNoField: true) == .inPlace)
        #expect(Self.way("", tellsNoField: true) == .byKey(.cleared))
    }
}
