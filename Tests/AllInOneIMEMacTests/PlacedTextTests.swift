import AllInOneIMEMac
import Testing

struct PlacedTextTests {
    private let text = PlacedText("把这个 pull request 合并到 main 分支，\n然后跑一下测试。")

    @Test(arguments: [
        "把这个 pull request 合并到 main 分支，\n然后跑一下测试。",
        "前面的字。把这个\u{A0}pull request 合并到 main 分支，\u{FFFC}\n\n然后跑一下测试。\u{200B}\n",
    ])
    func itIsSeenWhereItEndsAtTheCaret(_ before: String) { #expect(text.ends(before)) }

    @Test(arguments: ["", "把", "然后跑一下测试。", "把这个 pull request 合并到 main 分支，\n然后跑一下", "别的字。"])
    func anythingElseIsNotIt(_ before: String) { #expect(!text.ends(before)) }

    @Test func blanksAloneAreNeverSeen() { #expect(!PlacedText(" \n").ends(" \n")) }

    @Test func longTextIsReadOnlyNearTheCaret() { #expect(PlacedText(String(repeating: "字", count: 5000)).readLength < 100) }
}
