import Foundation
import Testing

/// At launch, before the event loop, `UpdateController.start()` cleared the update folders a helper never ran on
/// (`clearLeftovers()`, H26) on the main thread: each a copy of the apps, hundreds of MB, deleted with
/// `FileManager.removeItem` while the input method couldn't answer a key. The listing and the deletion now run off the
/// main thread, in a block of a background queue inside `clearLeftovers()`. Read from the input method's sources (its
/// executable target can't be linked into a test).
struct AuditCUpdateLeftoversTests {
    @Test func leftoverUpdatesAreDeletedOffTheMainThread() throws {
        let updates = try AuditCSource.code("Sources/AllInOneIME/Updates.swift")
        let clear = try AuditCSource.block(updates, "func clearLeftovers(")
        #expect(!AuditCSource.positions(of: "removeItem(", in: clear).isEmpty, "clearLeftovers deletes nothing:\n\(clear)")
        let deletes = AuditCSource.linesOnMainThread(with: "removeItem(", in: clear)
        #expect(deletes.isEmpty, "deleted on the main thread: \(deletes)")
        let listings = AuditCSource.linesOnMainThread(with: "contentsOfDirectory(", in: clear)
        #expect(listings.isEmpty, "listed on the main thread: \(listings)")
    }
}
