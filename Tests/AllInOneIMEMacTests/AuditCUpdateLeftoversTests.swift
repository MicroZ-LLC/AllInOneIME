import Foundation
import Testing

struct AuditCUpdateLeftoversTests {
    @Test func leftoverUpdatesAreDeletedOffTheMainThread() throws {
        let updates = try AuditCSource.code("Sources/AllInOneIME/Updates+Leftovers.swift")
        let clear = try AuditCSource.block(updates, "func clearLeftovers(")
        #expect(!AuditCSource.positions(of: "removeItem(", in: clear).isEmpty, "clearLeftovers deletes nothing:\n\(clear)")
        let deletes = AuditCSource.linesOnMainThread(with: "removeItem(", in: clear)
        #expect(deletes.isEmpty, "deleted on the main thread: \(deletes)")
        let listings = AuditCSource.linesOnMainThread(with: "contentsOfDirectory(", in: clear)
        #expect(listings.isEmpty, "listed on the main thread: \(listings)")
    }
}
