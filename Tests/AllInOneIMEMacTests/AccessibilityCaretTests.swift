import AllInOneIMEMac
import CoreGraphics
import Foundation
import Testing

/// The caret Accessibility tells (`PanelAnchor.accessibilityCaret`, `FocusedField.caret`'s): from the selected range an
/// app tells, which can be anything a buggy app sends (the 0.7.8 audit, C3). A range that doesn't add up is no caret,
/// never a trap; a well-formed one is read as before.
struct AccessibilityCaretTests {
    /// A field that tells a rect for any range at or after 0 (8 points a character), and what it was asked.
    final class Field {
        var asked: [String] = []
        let emptyRangeHeight: CGFloat

        init(emptyRangeHeight: CGFloat = 18) { self.emptyRangeHeight = emptyRangeHeight }

        func bounds(_ location: Int, _ length: Int) -> CGRect? {
            asked.append("\(location)+\(length)")
            guard location >= 0 else { return nil }
            return CGRect(x: 100 + CGFloat(location) * 8, y: 500, width: CGFloat(length) * 8, height: length == 0 ? emptyRangeHeight : 18)
        }
    }

    /// A location negative as an Int (2^63 and up as a CFIndex an app meant unsigned) or a selection past Int.max: no
    /// caret, and nothing asked of the field. (Before the fix, `location + length - 1` and `location - 1` trapped.)
    @Test(arguments: [(Int.min, 0), (Int.min, 5), (-1, 0), (Int.max - 1, 5), (Int.max, 1), (3, Int.max)])
    func aRangeThatDoesntAddUpIsNoCaret(_ location: Int, _ length: Int) {
        let field = Field()
        #expect(PanelAnchor.accessibilityCaret(location: location, length: length, bounds: field.bounds) == nil)
        #expect(field.asked.isEmpty)
    }

    @Test func aSelectionGoesByItsLastCharacter() {
        let field = Field()
        #expect(PanelAnchor.accessibilityCaret(location: 2, length: 3, bounds: field.bounds) == CGRect(x: 132, y: 500, width: 8, height: 18))
        #expect(field.asked == ["4+1"])
    }

    @Test func aCaretGoesByItsOwnRect() {
        let field = Field()
        #expect(PanelAnchor.accessibilityCaret(location: 3, length: 0, bounds: field.bounds) == CGRect(x: 124, y: 500, width: 0, height: 18))
        #expect(field.asked == ["3+0"])
    }

    /// No rect to go by for the empty range (none high): right after the character before.
    @Test func aCaretWithoutARectGoesAfterTheCharacterBefore() {
        let field = Field(emptyRangeHeight: 0)
        #expect(PanelAnchor.accessibilityCaret(location: 3, length: 0, bounds: field.bounds) == CGRect(x: 124, y: 500, width: 0, height: 18))
        #expect(field.asked == ["3+0", "2+1"])
    }

    /// At the start, with no rect for the empty range: none (the character before is asked for at -1, which reads none).
    @Test func aCaretAtTheStartWithoutARectIsNone() {
        let field = Field(emptyRangeHeight: 0)
        #expect(PanelAnchor.accessibilityCaret(location: 0, length: 0, bounds: field.bounds) == nil)
    }

    /// A negative length (as before): not a selection, the caret at its location.
    @Test func aNegativeLengthIsTheCaretAtItsLocation() {
        let field = Field()
        #expect(PanelAnchor.accessibilityCaret(location: 3, length: -1, bounds: field.bounds) == CGRect(x: 124, y: 500, width: 0, height: 18))
    }
}
