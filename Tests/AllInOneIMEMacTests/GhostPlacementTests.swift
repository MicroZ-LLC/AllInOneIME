import AllInOneIMEMac
import CoreGraphics
import Testing

struct GhostPlacementTests {
    let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)
    let caret = CGRect(x: 100, y: 500, width: 0, height: 18)
    let size = CGSize(width: 300, height: 16)
    let chrome: CGFloat = 30
    let few: CGFloat = 26

    func frame(_ size: CGSize? = nil, caret: CGRect? = nil, visible: CGRect? = nil, field: CGRect? = nil, few: CGFloat? = nil) -> CGRect? {
        GhostPlacement.frame(size: size ?? self.size, caret: caret ?? self.caret, visible: visible ?? screen, field: field,
                             chrome: chrome, minimumText: few ?? self.few)
    }

    @Test func rightAfterTheCaretOnItsLine() {
        #expect(frame() == CGRect(x: 101, y: 500, width: 300, height: 18))
        let edge = frame(caret: CGRect(x: 1300, y: 500, width: 0, height: 18))
        #expect(edge?.maxX == 1440)
    }

    @Test func underTheLineWhenTextFollows() {
        func below(_ caret: CGRect) -> CGRect? {
            GhostPlacement.frame(size: size, caret: caret, visible: screen, field: nil, chrome: chrome, minimumText: few, below: true)
        }
        #expect(below(caret) == CGRect(x: 101, y: 482, width: 300, height: 16))
        #expect(below(CGRect(x: 100, y: 5, width: 0, height: 18)) == CGRect(x: 101, y: 25, width: 300, height: 16), "above it at the screen's end")
    }

    @Test func aNarrowFieldCutsItAtTheFieldsEdge() {
        let field = CGRect(x: 40, y: 490, width: 200, height: 40)
        let cut = frame(field: field)
        #expect(cut?.minX == 101 && cut?.maxX == 240, "\(String(describing: cut))")
        #expect(frame(field: CGRect(x: 40, y: 490, width: 800, height: 40))?.width == 300)
        #expect(frame(field: CGRect(x: 600, y: 0, width: 50, height: 50))?.width == 300)
    }

    @Test func tooLittleRoomForItsTextShowsNothing() {
        let field = CGRect(x: 40, y: 490, width: 200, height: 40)
        func at(_ x: CGFloat) -> CGRect { CGRect(x: x, y: 500, width: 0, height: 18) }
        #expect(frame(caret: at(239), field: field) == nil)
        #expect(frame(caret: at(240 - 1 - chrome), field: field) == nil)
        let least = frame(caret: at(240 - 1 - chrome - few), field: field)
        #expect(least?.width == chrome + few && least?.maxX == 240, "\(String(describing: least))")
        #expect(frame(caret: at(240 - chrome - few), field: field) == nil)
        #expect(frame(caret: at(1440 - 1 - chrome))?.width == nil)
        #expect(frame(caret: at(1440 - 1 - chrome - few))?.width == chrome + few)
        let short = CGSize(width: chrome + 10, height: 16)
        #expect(frame(short, caret: at(240 - 1 - chrome - 10), field: field, few: 10)?.width == chrome + 10)
        #expect(frame(short, caret: at(240 - chrome - 10), field: field, few: 10) == nil)
    }

    @Test func theLineAsNarrowAsACaretIsTheCaret() {
        let notesLine = CGRect(x: 883.7, y: 426, width: 1, height: 16)
        let notesCaret = CGRect(x: 883.7, y: 442, width: 0, height: 16)
        let notesPrevious = CGRect(x: 870.8, y: 442, width: 12.9, height: 16)
        let placed = GhostPlacement.line(notesLine, caret: notesCaret, previous: notesPrevious)
        #expect(placed?.line == notesLine && placed?.x == 883.7, "\(String(describing: placed))")
        let wide = CGRect(x: 40, y: 500, width: 400, height: 18)
        #expect(GhostPlacement.line(wide, caret: CGRect(x: 120, y: 500, width: 0, height: 18), previous: nil)?.x == 120)
        #expect(GhostPlacement.line(wide, caret: CGRect(x: 120, y: 511, width: 0, height: 18),
                                    previous: CGRect(x: 100, y: 501, width: 12, height: 18))?.x == 112)
        #expect(GhostPlacement.line(wide, caret: CGRect(x: 120, y: 540, width: 0, height: 18), previous: nil) == nil)
        #expect(GhostPlacement.line(nil, caret: nil, previous: nil) == nil)
        #expect(GhostPlacement.line(nil, caret: CGRect(x: 120, y: 500, width: 0, height: 18), previous: nil)?.x == 120)
    }
}
