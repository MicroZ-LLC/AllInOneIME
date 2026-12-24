import AllInOneIMEMac
import CoreGraphics
import Foundation
import Testing

struct AccessibilityCaretTests {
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

    @Test(arguments: [(Int.min, 0), (Int.min, 5), (-1, 0), (Int.max - 1, 5), (Int.max, 1), (3, Int.max), (3, -1)])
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

    @Test func aCaretWithoutARectGoesAfterTheCharacterBefore() {
        let field = Field(emptyRangeHeight: 0)
        #expect(PanelAnchor.accessibilityCaret(location: 3, length: 0, bounds: field.bounds) == CGRect(x: 124, y: 500, width: 0, height: 18))
        #expect(field.asked == ["3+0", "2+1"])
    }

    @Test func aCaretAtTheStartWithoutARectIsNone() {
        let field = Field(emptyRangeHeight: 0)
        #expect(PanelAnchor.accessibilityCaret(location: 0, length: 0, bounds: field.bounds) == nil)
    }
}
