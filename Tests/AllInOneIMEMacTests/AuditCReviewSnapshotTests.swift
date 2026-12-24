import AppKit
import Foundation
import Testing
@testable import AllInOneIMEMac

@Suite(.serialized)
@MainActor
struct AuditCReviewSnapshotTests {
    static let neverGiven = NSPasteboard.PasteboardType("com.allinoneime.inputmethod.tests.never-given")

    static func copiedWithAnUnreadableType() -> NSPasteboard {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.allinoneime.inputmethod.tests.review-snapshot.\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.declareTypes([.string, neverGiven], owner: nil)
        pasteboard.setString("what the user copied", forType: .string)
        return pasteboard
    }

    @Test func aTypeWhoseDataCantBeReadTakesNoSnapshot() async throws {
        let pasteboard = Self.copiedWithAnUnreadableType()
        defer { pasteboard.releaseGlobally() }
        let name = pasteboard.name
        let asked = Date()
        let seen = await ClipboardReader.read(within: 60) { () -> (listed: [String], read: [String]) in
            guard let connection = PasteboardConnection(name) else { return ([], []) }
            let listed = connection.items.flatMap(\.types)
            let read = connection.items.flatMap { item in item.types.filter { connection.data(item, $0) != nil } }
            return (listed, read)
        }
        let took = Date().timeIntervalSince(asked)
        let found = try #require(seen, "not read in time")
        try #require(found.listed.contains(Self.neverGiven.rawValue), "the type isn't listed: \(found.listed)")
        try #require(!found.read.contains(Self.neverGiven.rawValue), "the type's data was read: \(found.read)")
        try #require(found.read.contains(NSPasteboard.PasteboardType.string.rawValue), "its text wasn't read: \(found.read)")
        try #require(took < 30, "the read took \(took) s: what follows would be the time limit's nil")

        let snapshot = await ClipboardSnapshot.take(pasteboard, access: .allowed, within: 60)
        #expect(snapshot == nil, "kept without the type that couldn't be read: \(snapshot?.items.map { $0.map(\.type.rawValue) } ?? [])")
    }
}
