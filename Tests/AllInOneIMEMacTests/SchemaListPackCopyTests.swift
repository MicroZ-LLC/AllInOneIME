import Foundation
import Testing
@testable import AllInOneIMECore

struct SchemaListPackCopyTests {
    let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    @Test func thePacksCopyIsTheAppsToReplace() throws {
        let copy = try String(contentsOf: root.appendingPathComponent("Resources/rime/default.custom.yaml"), encoding: .utf8)
        #expect(PinyinScheme.earlierSchemaLists.last == copy)
        #expect(PinyinScheme.ownsSchemaList(copy) && PinyinScheme.listedSchemas(copy) == [PinyinScheme.fullSchema])
    }
}
