import AllInOneIMEMac
import CoreGraphics
import Testing

extension GhostPlacementTests {
    @Test func theSelfTestsNarrowFieldCutsItAtItsEdge() {
        let field = CGRect(x: 240, y: 360, width: 160, height: 72)
        let caret = CGRect(x: 319, y: 374, width: 0, height: 18)
        let frame = frame(CGSize(width: 144, height: 18), caret: caret, field: field)
        #expect(frame == CGRect(x: 320, y: 374, width: 80, height: 18), "\(String(describing: frame))")
    }
}
