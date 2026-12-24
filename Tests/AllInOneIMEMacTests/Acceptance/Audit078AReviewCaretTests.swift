import AllInOneIMEMac
import CoreGraphics
import Foundation
import Testing

struct Audit078AReviewCaretTests {
    final class Field {
        var asked: [String] = []

        func bounds(_ location: Int, _ length: Int) -> CGRect? {
            asked.append("\(location)+\(length)")
            guard location >= 0 else { return nil }
            return CGRect(x: 100 + CGFloat(location) * 8, y: 500, width: CGFloat(max(length, 0)) * 8, height: 18)
        }
    }

    @Test(arguments: [(3, -1), (0, -1), (5, Int.min)])
    func aNegativeLengthIsNoCaret(_ location: Int, _ length: Int) {
        let field = Field()
        let caret = PanelAnchor.accessibilityCaret(location: location, length: length, bounds: field.bounds)
        #expect(caret == nil, "\(String(describing: caret))")
        #expect(field.asked.isEmpty, "\(field.asked)")
    }

    @Test func aWellFormedCaretAndSelectionGiveTheirRects() {
        let caret = Field()
        #expect(PanelAnchor.accessibilityCaret(location: 3, length: 0, bounds: caret.bounds) == CGRect(x: 124, y: 500, width: 0, height: 18))
        #expect(caret.asked == ["3+0"])
        let selection = Field()
        #expect(PanelAnchor.accessibilityCaret(location: 2, length: 3, bounds: selection.bounds) == CGRect(x: 132, y: 500, width: 8, height: 18))
        #expect(selection.asked == ["4+1"])
    }
}
