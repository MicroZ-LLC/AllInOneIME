import CoreGraphics
import Testing

struct LarkScreenOrderAcceptanceTests {
    static let texts = ["Order one: the oldest line on screen", "Order two: the second line on screen", "Order three: the third line on screen",
                        "Order four: the newest line on screen"]

    static func frame(row: Int) -> CGRect { CGRect(x: 320, y: 60 + 100 * CGFloat(row), width: 400, height: 20) }

    static func page(_ placed: [(text: String, frame: CGRect)]) -> [LarkNode] {
        var nodes = [LarkConversation.group(at: 11, frame: LarkGeometry.messages)]
        for entry in placed { nodes.append(LarkConversation.text(entry.text, at: 12, frame: entry.frame)) }
        return nodes + LarkConversation.composer(at: 11)
    }

    static func placed(_ order: [Int]) -> [(text: String, frame: CGRect)] { order.map { (texts[$0], frame(row: $0)) } }

    @Test func textsInAnotherTreeOrderComeOutInScreenOrder() {
        let control = LarkPane.read(Self.page(Self.placed([0, 1, 2, 3])))
        #expect(control.lines == Self.texts, "control: texts in screen order gave \(control.lines)")
        let shuffled = LarkPane.read(Self.page(Self.placed([2, 0, 3, 1])))
        #expect(shuffled.lines == Self.texts, "texts in tree order 3, 1, 4, 2 gave \(shuffled.lines), not screen order")
    }

    @Test func theCharacterLimitKeepsTheTwoBottomMostTextsEvenWhenTheyComeFirstInTheTree() {
        let limit = 70
        let control = LarkPane.read(Self.page(Self.placed([0, 1, 2, 3])), characters: limit)
        #expect(control.lines.last == Self.texts[3] && control.lines.joined().contains("three"), "control: tree order = screen order gave \(control.lines)")
        let reversed = LarkPane.read(Self.page(Self.placed([3, 2, 1, 0])), characters: limit)
        let joined = reversed.lines.joined(separator: "\n")
        #expect(reversed.lines.last == Self.texts[3], "the newest text is not last: \(reversed.lines)")
        #expect(joined.contains("three") && joined.contains("newest"), "the two bottom-most texts were not taken: \(reversed.lines)")
        #expect(!joined.contains("oldest") && !joined.contains("second"), "an upper text was taken instead: \(reversed.lines)")
        #expect(reversed.lines.count == 2, "expected the two bottom-most texts, got \(reversed.lines)")
    }

    @Test func textsWithTheSameTopKeepTheirTreeOrder() {
        let top = (text: "Tie top: above both", frame: Self.frame(row: 0))
        let bottom = (text: "Tie bottom: below both", frame: Self.frame(row: 3))
        let zulu = (text: "Tie Zulu: first in the tree", frame: CGRect(x: 320, y: 260, width: 200, height: 20))
        let alpha = (text: "Tie Alpha: second in the tree", frame: CGRect(x: 540, y: 260, width: 200, height: 40))
        let expected = [top.text, zulu.text, alpha.text, bottom.text]
        #expect(LarkPane.read(Self.page([top, zulu, alpha, bottom])).lines == expected, "equal tops left their tree order")
        #expect(LarkPane.read(Self.page([top, alpha, zulu, bottom])).lines == [top.text, alpha.text, zulu.text, bottom.text],
                "equal tops left their tree order (swapped)")
    }
}
