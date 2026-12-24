import AllInOneIMEMac
import Foundation
import Testing

struct AuditCKeptImageFileTests {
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

    @Test func pastingAKeptImageReadsItsFileOffTheMainThread() throws {
        let pictures = try AuditCSource.code("Sources/AllInOneIME/InputController+Pictures.swift")
        let paste = try AuditCSource.block(pictures, "func pasteKeptImage(")
        #expect(!paste.contains("imageData("), "the PNG read on the main thread:\n\(paste)")
        let reads = AuditCSource.linesOnMainThread(with: "Data(contentsOf:", in: paste)
        #expect(reads.isEmpty, "read on the main thread: \(reads)")
    }
}
