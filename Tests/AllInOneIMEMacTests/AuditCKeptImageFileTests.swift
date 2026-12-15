import AllInOneIMEMac
import Foundation
import Testing

/// A kept clipboard-history image pasted from ⌃V's panel had its PNG read from disk on the main thread
/// (`ClipboardHistoryStore.imageData`, H14). The store now says where the file is (`imageFile`, no file read) and the input
/// method reads it off the main thread.
struct AuditCKeptImageFileTests {
    /// A kept image's file holds its PNG, as `imageData` reads it; an image not kept has none.
    @Test func aKeptImagesFileHoldsItsPNG() throws {
        let folder = try ClipboardHistoryRecordingTests.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ClipboardHistoryStore.loaded(url: folder.appendingPathComponent("clipboard-history.json"))
        let shot = ClipboardHistoryRecordingTests.png(20, 10)
        #expect(store.recordImage(shot, at: Date(timeIntervalSince1970: 1_800_000_000), limit: 20))
        let id = try #require(store.items.first?.image?.id)
        let file = try #require(store.imageFile(id), "a kept image has no file")
        let png = try Data(contentsOf: file)
        #expect(png == shot.data)
        #expect(png == store.imageData(id))
        #expect(store.imageFile("0000000000000000000000000000000000000000000000000000000000000000") == nil, "an image never kept")
        store.clear()
        #expect(store.imageFile(id) == nil, "an image no longer kept")
        store.waitForWrites()
    }

    /// From the input method's sources (its executable target can't be linked into a test): pasting a kept image reads
    /// its file nowhere on the main thread.
    @Test func pastingAKeptImageReadsItsFileOffTheMainThread() throws {
        let pictures = try AuditCSource.code("Sources/AllInOneIME/InputController+Pictures.swift")
        let paste = try AuditCSource.block(pictures, "func pasteKeptImage(")
        #expect(!paste.contains("imageData("), "the PNG read on the main thread:\n\(paste)")
        let reads = AuditCSource.linesOnMainThread(with: "Data(contentsOf:", in: paste)
        #expect(reads.isEmpty, "read on the main thread: \(reads)")
    }
}
