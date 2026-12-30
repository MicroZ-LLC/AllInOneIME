import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore
@testable import AllInOneIMERime

struct ZhuyinMarksTests {
    let root = TestScratch.temporary("rime-zhuyin-marks-\(UUID().uuidString)")

    @Test(.enabled(if: ZhuyinSchemaTests.runs, "needs rime-ice, the Zhuyin data and OpenCC's data (make deps)"))
    func aMarkTypedAfterAWordPutsBothIn() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try RimeWorker.run("zhuyin-marks", root: root)
    }

    static let marks = [("!", "！"), ("(", "（"), (")", "）"), ("^", "……"), ("&", "&"), ("<", "，"), (">", "。")]

    static let scenarios: [String: @Sendable (URL) throws -> Void] = [
        "zhuyin-marks": { root in
            let session = try ZhuyinTaiwanWordsTests.startedInTaiwansCharacters(root)
            session.learns = true
            func press(_ text: String, mask: Int32 = 0) {
                for byte in text.utf8 { _ = session.processKey(Int32(byte), mask: mask) }
            }
            for (key, mark) in marks {
                session.clearComposition()
                press("su3cl3")
                press(key, mask: RimeKey.shiftMask)
                let put = session.takeCommit()
                #expect(put == "你好" + mark && !session.snapshot().isComposing, "\(key): \(put ?? "nothing")")
            }
            press("su3cl3")
            let rows = session.snapshot().candidates
            #expect(rows.map(\.label) == ["", "⇧2", "⇧3", "⇧4", "⇧5"], "\(rows)")
            press("@", mask: RimeKey.shiftMask)
            #expect(session.takeCommit() == nil && session.snapshot().preedit == rows[1].text, "\(session.snapshot().preedit)")
        },
    ]
}
