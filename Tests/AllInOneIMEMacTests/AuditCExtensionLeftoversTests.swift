import Foundation
import Testing

struct AuditCExtensionLeftoversTests {
    @Test func leftoverClonesAreDeletedOffTheMainThread() throws {
        let controller = try AuditCSource.code("Sources/AllInOneIME/ExtensionSourceController.swift")
        let start = try AuditCSource.block(controller, "func start(")
        #expect(!AuditCSource.positions(of: "removeLeftovers(", in: start).isEmpty, "start() no longer clears the leftovers:\n\(start)")
        let onMain = AuditCSource.linesOnMainThread(with: "removeLeftovers(", in: start)
        #expect(onMain.isEmpty, "the leftovers deleted on the main thread: \(onMain)")
    }
}
