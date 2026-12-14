import AppKit
import Foundation
import Testing
@testable import AllInOneIMEMac

/// The review of 0.7.8's freeze audit, part C: a paste of ours (`TerminalPaste`) keeps what is on the clipboard
/// (`ClipboardSnapshot.take(_:access:within:)`), writes its own, pastes, and puts what it kept back. A type an item lists
/// whose data can't be read was dropped from what is kept, which was kept all the same: put back, the user's clipboard
/// came back without it (the rich text, the image an app offers beside its text). Where any type can't be read, nothing
/// is kept (nil: the paste leaves the clipboard alone). On a pasteboard of the test's own.
@Suite(.serialized)
@MainActor
struct AuditCReviewSnapshotTests {
    /// A type the test declares on its pasteboard and never gives data for: listed, unreadable.
    static let neverGiven = NSPasteboard.PasteboardType("com.allinoneime.inputmethod.tests.never-given")

    /// A pasteboard of the test's own with text on it, and `neverGiven` declared beside it (the way an app promises a
    /// type: `declareTypes`), its data never given.
    static func copiedWithAnUnreadableType() -> NSPasteboard {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.allinoneime.inputmethod.tests.review-snapshot.\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.declareTypes([.string, neverGiven], owner: nil)
        pasteboard.setString("what the user copied", forType: .string)
        return pasteboard
    }

    /// The type is listed and its data can't be read, as the snapshot's reader reads it (a connection of its own, on the
    /// reader's queue), at once (not the reader's time limit). Then no snapshot is taken: one without it, put back after
    /// the paste, would lose it.
    @Test func aTypeWhoseDataCantBeReadTakesNoSnapshot() async throws {
        let pasteboard = Self.copiedWithAnUnreadableType()
        defer { pasteboard.releaseGlobally() }
        let name = pasteboard.name
        let asked = Date()
        let seen = await ClipboardReader.read(within: 2) { () -> (listed: [String], read: [String]) in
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
        try #require(took < 1, "the read took \(took) s: what follows would be the time limit's nil")

        let snapshot = await ClipboardSnapshot.take(pasteboard, access: .allowed, within: 2)
        #expect(snapshot == nil, "kept without the type that couldn't be read: \(snapshot?.items.map { $0.map(\.type.rawValue) } ?? [])")
    }
}
