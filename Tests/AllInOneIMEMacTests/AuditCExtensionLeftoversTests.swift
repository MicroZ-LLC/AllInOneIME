import Foundation
import Testing

/// At launch, `ExtensionSourceController.start()` deleted on the main thread what an interrupted add or re-clone left
/// (`plainManager.removeLeftovers()`, H27: whole git clones, `.tmp-*`, `.old-*` and the staging folder). The call now runs
/// off the main thread, in a block of a background queue inside `start()`. Read from the input method's sources (its
/// executable target can't be linked into a test).
struct AuditCExtensionLeftoversTests {
    @Test func leftoverClonesAreDeletedOffTheMainThread() throws {
        let controller = try AuditCSource.code("Sources/AllInOneIME/ExtensionSourceController.swift")
        let start = try AuditCSource.block(controller, "func start(")
        #expect(!AuditCSource.positions(of: "removeLeftovers(", in: start).isEmpty, "start() no longer clears the leftovers:\n\(start)")
        let onMain = AuditCSource.linesOnMainThread(with: "removeLeftovers(", in: start)
        #expect(onMain.isEmpty, "the leftovers deleted on the main thread: \(onMain)")
    }
}
