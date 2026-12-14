import AllInOneIMEMac
import CoreGraphics
import Foundation
import Testing

// A reproduction for what the independent review of the 0.7.8 audit's fixes (audit A, PR #311) found in the Mac shell,
// written from the review's text by the independent test author (AGENTS.md rules 11 and 20):
//  R4. `PanelAnchor.accessibilityCaret` takes a negative length an app's Accessibility tells (`AXSelectedTextRange`, an
//      unsigned 0 - 1 seen as a CFIndex) as a caret at the location, where the changelog (changes/audit-a.md) says a range
//      that doesn't add up, a negative length included, is treated as telling none. Expected: no caret (nil), and the
//      field asked nothing, as for the other ranges that don't add up; a well-formed caret and selection as before.
//
// Nothing traps here (the caret's own rect is asked for), so the tests run in the test process.

struct Audit078AReviewCaretTests {
    /// A field that tells a rect for any range at or after 0 (8 points a character, a line high), and what it was asked.
    final class Field {
        var asked: [String] = []

        func bounds(_ location: Int, _ length: Int) -> CGRect? {
            asked.append("\(location)+\(length)")
            guard location >= 0 else { return nil }
            return CGRect(x: 100 + CGFloat(location) * 8, y: 500, width: CGFloat(max(length, 0)) * 8, height: 18)
        }
    }

    /// R4. A selected range with a negative length (at the start, inside the text, Int.min): no caret, and nothing asked of
    /// the field. (Fails today: the caret's rect at the location, `bounds(location, 0)` asked.)
    @Test(arguments: [(3, -1), (0, -1), (5, Int.min)])
    func aNegativeLengthIsNoCaret(_ location: Int, _ length: Int) {
        let field = Field()
        let caret = PanelAnchor.accessibilityCaret(location: location, length: length, bounds: field.bounds)
        #expect(caret == nil, "\(String(describing: caret))")
        #expect(field.asked.isEmpty, "\(field.asked)")
    }

    /// The control (passes today): a caret (an empty range) goes by its own rect, a selection by its last character.
    @Test func aWellFormedCaretAndSelectionGiveTheirRects() {
        let caret = Field()
        #expect(PanelAnchor.accessibilityCaret(location: 3, length: 0, bounds: caret.bounds) == CGRect(x: 124, y: 500, width: 0, height: 18))
        #expect(caret.asked == ["3+0"])
        let selection = Field()
        #expect(PanelAnchor.accessibilityCaret(location: 2, length: 3, bounds: selection.bounds) == CGRect(x: 132, y: 500, width: 8, height: 18))
        #expect(selection.asked == ["4+1"])
    }
}
