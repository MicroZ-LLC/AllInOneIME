import Foundation
import Testing
@testable import AllInOneIMECore

struct SchemaListPackCopyTests {
    @Test(.enabled(if: UnpackedChinesePack.runs, "needs the Chinese pack (make deps)"))
    func thePacksCopyIsTheAppsToReplace() throws {
        let copy = try String(contentsOf: UnpackedChinesePack.data.appendingPathComponent("default.custom.yaml"), encoding: .utf8)
        #expect(PinyinScheme.earlierSchemaLists.last == copy)
        #expect(PinyinScheme.ownsSchemaList(copy) && PinyinScheme.listedSchemas(copy) == [PinyinScheme.fullSchema])
    }
}
