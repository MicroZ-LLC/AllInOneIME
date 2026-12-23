import AllInOneIMETestSupport
import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Foundation
import Testing

@Suite(.removesItsScratch)
struct ClipboardHistoryRecordingTests {
    final class FakePasteboard: ClipboardSource {
        var changeCount = 0
        var access = ClipboardAccess.allowed
        var copiedTypes: [String] = []
        var copiedText: String?
        var copiedImage: ClipboardImage?
        private(set) var reads = 0

        var types: [String] {
            reads += 1
            return copiedTypes
        }

        func text() -> String? {
            reads += 1
            return copiedText
        }

        func image() -> ClipboardImage? {
            reads += 1
            return copiedImage
        }

        func copy(image: ClipboardImage, types: [String] = ["public.png"]) {
            (copiedImage, copiedText, copiedTypes) = (image, nil, types)
            changeCount += 1
        }

        func copy(_ text: String?, types: [String] = ["public.utf8-plain-text"]) {
            (copiedText, copiedTypes, copiedImage) = (text, types, nil)
            changeCount += 1
        }
    }

    static func folder() throws -> URL {
        let folder = TestScratch.temporary("clipboard-history-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func recorder(in folder: URL, secure: @escaping () -> Bool = { false },
                         frontmost: @escaping () -> String? = { "com.apple.TextEdit" }) -> (ClipboardRecorder, FakePasteboard) {
        let pasteboard = FakePasteboard()
        let store = ClipboardHistoryStore.loaded(url: folder.appendingPathComponent("clipboard-history.json"))
        var clock = Date(timeIntervalSince1970: 1_800_000_000)
        let recorder = ClipboardRecorder(source: pasteboard, store: store, secureInput: secure, frontmostApp: frontmost, now: {
            clock += 1
            return clock
        })
        recorder.imageWork = { prepare, done in done(prepare()) }
        return (recorder, pasteboard)
    }

    static func texts(_ recorder: ClipboardRecorder) -> [String] { recorder.store.items.map(\.text) }

    @Test func eachCopyIsKeptNewestFirstAndOnce() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard) = Self.recorder(in: folder)
        #expect(recorder.poll(limit: 20) == .notText, "nothing on the clipboard at the first look")
        for text in ["one", "two", "three"] {
            pasteboard.copy(text)
            #expect(recorder.poll(limit: 20) == .recorded)
            #expect(recorder.poll(limit: 20) == .unchanged, "no change, nothing read again")
        }
        #expect(Self.texts(recorder) == ["three", "two", "one"])
        pasteboard.copy("one")
        #expect(recorder.poll(limit: 20) == .recorded)
        #expect(Self.texts(recorder) == ["one", "three", "two"], "copied again: to the top, once")
        let copiedAt = recorder.store.items[0].copiedAt
        pasteboard.copy("one")
        #expect(recorder.poll(limit: 20) == .same && recorder.store.items[0].copiedAt == copiedAt, "the newest again: as it was")
        let again = ClipboardHistoryStore.loaded(url: recorder.store.url)
        #expect(again.items == recorder.store.items)
    }

    @Test func theLimitDropsTheOldest() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard) = Self.recorder(in: folder)
        for index in 1...7 {
            pasteboard.copy("copy \(index)")
            recorder.poll(limit: 5)
        }
        #expect(Self.texts(recorder) == (3...7).reversed().map { "copy \($0)" })
        recorder.store.trim(to: 2)
        #expect(Self.texts(recorder) == ["copy 7", "copy 6"], "a lower limit: the oldest go at once")
        #expect(ClipboardHistoryStore.loaded(url: recorder.store.url).items.map(\.text) == ["copy 7", "copy 6"], "and from the file")
    }

    @Test func nothingIsReadWhileReadingWouldAsk() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard) = Self.recorder(in: folder)
        for access in [ClipboardAccess.asks, .notListed, .denied] {
            pasteboard.access = access
            pasteboard.copy("secret \(access)")
            #expect(recorder.poll(limit: 20) == .notAllowed && recorder.access == access)
        }
        #expect(pasteboard.reads == 0 && recorder.store.items.isEmpty)
        pasteboard.access = .allowed
        pasteboard.copy("allowed now")
        #expect(recorder.poll(limit: 20) == .recorded && Self.texts(recorder) == ["allowed now"])
    }

    @Test func notDuringSecureInput() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var secure = false
        let (recorder, pasteboard) = Self.recorder(in: folder, secure: { secure })
        recorder.poll(limit: 20)
        secure = true
        pasteboard.copy("hunter2")
        #expect(recorder.poll(limit: 20) == .secureInput)
        recorder.poll(limit: 20)
        pasteboard.copy("hunter3")
        secure = false
        #expect(recorder.poll(limit: 20) == .secureInput, "secure input on at the look before the change")
        pasteboard.copy("fine")
        #expect(recorder.poll(limit: 20) == .recorded)
        #expect(Self.texts(recorder) == ["fine"])
    }

    @Test func notCopiedInAPasswordManager() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var app: String? = "com.apple.Safari"
        let (recorder, pasteboard) = Self.recorder(in: folder, frontmost: { app })
        recorder.poll(limit: 20)
        app = "com.apple.keychainaccess"
        pasteboard.copy("hunter2")
        #expect(recorder.poll(limit: 20) == .passwordManager)
        app = "com.bitwarden.desktop"
        pasteboard.copy(image: Self.png(4, 4))
        #expect(recorder.poll(limit: 20) == .passwordManager, "an image too")
        recorder.poll(limit: 20)
        pasteboard.copy("hunter3")
        app = "com.apple.Safari"
        #expect(recorder.poll(limit: 20) == .passwordManager, "a password manager frontmost at the look before the change")
        pasteboard.copy("fine")
        #expect(recorder.poll(limit: 20) == .recorded)
        #expect(Self.texts(recorder) == ["fine"])
        recorder.store.waitForWrites()
        #expect(!(try String(contentsOf: recorder.store.url, encoding: .utf8)).contains("hunter"))
    }

    @Test func neverRecorded() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard) = Self.recorder(in: folder)
        for marker in ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "org.nspasteboard.AutoGeneratedType",
                       "com.agilebits.onepassword"] {
            pasteboard.copy("password", types: ["public.utf8-plain-text", marker])
            #expect(recorder.poll(limit: 20) == .marked, "\(marker)")
        }
        pasteboard.copy("Report.pdf", types: ["public.file-url", "public.utf8-plain-text"])
        #expect(recorder.poll(limit: 20) == .marked, "a file")
        pasteboard.copy(nil, types: ["public.png"])
        #expect(recorder.poll(limit: 20) == .notText, "an image")
        pasteboard.copy(" \n\t ")
        #expect(recorder.poll(limit: 20) == .blank)
        pasteboard.copy(String(repeating: "a", count: ClipboardHistoryItem.maxLength + 1))
        #expect(recorder.poll(limit: 20) == .tooLong)
        pasteboard.copy(String(repeating: "a", count: ClipboardHistoryItem.maxLength))
        #expect(recorder.poll(limit: 20) == .recorded, "100,000 characters: kept")
        #expect(recorder.store.items.count == 1)
    }

    @Test func theFileIsTheUsersOnlyAndClearDeletesIt() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard) = Self.recorder(in: folder)
        pasteboard.copy("kept")
        recorder.poll(limit: 20)
        recorder.store.waitForWrites()
        let url = recorder.store.url
        let mode = try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
        #expect(mode == 0o600, "mode \(String(mode ?? 0, radix: 8))")
        #expect(try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        pasteboard.copy("again")
        recorder.poll(limit: 20)
        recorder.store.waitForWrites()
        #expect((try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int) == 0o600, "each write")
        #expect(try url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        recorder.store.clear()
        recorder.store.waitForWrites()
        #expect(!FileManager.default.fileExists(atPath: url.path) && recorder.store.items.isEmpty)
        #expect(ClipboardHistoryStore.loaded(url: url).items.isEmpty)
        recorder.forget()
        pasteboard.copy("after")
        #expect(recorder.poll(limit: 20) == .recorded && Self.texts(recorder) == ["after"])
        recorder.store.waitForWrites()
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func clearDoesntRecordWhatIsOnTheClipboardAgain() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard) = Self.recorder(in: folder)
        pasteboard.copy("cleared")
        #expect(recorder.poll(limit: 20) == .recorded)
        recorder.store.clear()
        recorder.forget()
        let reads = pasteboard.reads
        #expect(recorder.poll(limit: 20) == .unchanged && recorder.store.items.isEmpty && pasteboard.reads == reads,
                "the next look: what was copied before Clear stays out")
        #expect(recorder.poll(limit: 20) == .unchanged && recorder.store.items.isEmpty)
        pasteboard.copy("while off")
        recorder.forget()
        #expect(recorder.poll(limit: 20) == .unchanged && recorder.store.items.isEmpty)
        pasteboard.copy("later")
        #expect(recorder.poll(limit: 20) == .recorded && Self.texts(recorder) == ["later"])
    }

    @Test func thePutBackAfterAPasteOfOursIsNeverRecorded() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var secure = true
        let (recorder, pasteboard) = Self.recorder(in: folder, secure: { secure })
        pasteboard.copy("token")
        #expect(recorder.poll(limit: 20) == .secureInput)
        secure = false
        recorder.poll(limit: 20)
        let was = pasteboard.changeCount
        pasteboard.copy("pasted", types: ["public.utf8-plain-text", "org.nspasteboard.TransientType"])
        #expect(recorder.poll(limit: 20) == .marked)
        pasteboard.copy("token")
        recorder.putBack(at: pasteboard.changeCount, asAt: was)
        #expect(recorder.poll(limit: 20) == .unchanged && recorder.store.items.isEmpty, "the token put back: not recorded")
        pasteboard.copy("kept")
        #expect(recorder.poll(limit: 20) == .recorded)
        let kept = pasteboard.changeCount
        pasteboard.copy("pasted", types: ["public.utf8-plain-text", "org.nspasteboard.TransientType"])
        pasteboard.copy("kept")
        recorder.putBack(at: pasteboard.changeCount, asAt: kept)
        #expect(recorder.poll(limit: 20) == .unchanged && recorder.clipboardIsNewest, "the newest still")
        pasteboard.copy("pasted", types: ["public.utf8-plain-text", "org.nspasteboard.TransientType"])
        recorder.store.clear()
        recorder.forget()
        pasteboard.copy("kept")
        recorder.putBack(at: pasteboard.changeCount, asAt: kept)
        #expect(recorder.poll(limit: 20) == .unchanged && recorder.store.items.isEmpty && !recorder.clipboardIsNewest,
                "what Clear History removed stays out")
        pasteboard.copy("a")
        #expect(recorder.poll(limit: 20) == .recorded && Self.texts(recorder) == ["a"])
        pasteboard.copy("unseen")
        let unseen = pasteboard.changeCount
        pasteboard.copy("pasted", types: ["public.utf8-plain-text", "org.nspasteboard.TransientType"])
        pasteboard.copy("unseen")
        recorder.putBack(at: pasteboard.changeCount, asAt: unseen)
        #expect(recorder.poll(limit: 20) == .recorded && Self.texts(recorder) == ["unseen", "a"])
    }

    @Test func anUnreadableFileIsEmpty() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("clipboard-history.json")
        try Data("not json".utf8).write(to: url)
        let store = ClipboardHistoryStore.loaded(url: url)
        #expect(store.items.isEmpty)
        store.record("new", at: Date(), limit: 20)
        #expect(ClipboardHistoryStore.loaded(url: url).items.map(\.text) == ["new"])
    }

    @Test func anItemThatCantBeReadIsSkippedAndTheRestKept() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("clipboard-history.json")
        let first = ClipboardHistoryStore.loaded(url: url)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        first.recordImage(Self.png(10, 10, shade: 0.2), at: date, limit: 20)
        first.record("a text", at: date + 1, limit: 20)
        first.recordImage(Self.png(10, 10, shade: 0.8), at: date + 2, limit: 20)
        first.recordImage(Self.png(10, 10, shade: 0.5), at: date + 3, limit: 20)
        let ids = first.items.compactMap { $0.image?.id }
        #expect(ids.count == 3)
        first.waitForWrites()
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var items = try #require(json["items"] as? [[String: Any]])
        var damaged = try #require(items[0]["image"] as? [String: Any])
        damaged["width"] = nil
        items[0]["image"] = damaged
        items.insert(["text": 5], at: 2)
        json["items"] = items
        let written = try JSONSerialization.data(withJSONObject: json)
        try written.write(to: url)
        let store = ClipboardHistoryStore.loaded(url: url)
        #expect(store.items.map(\.text) == ["", "a text", ""], "the items it can read")
        #expect(store.items.compactMap { $0.image?.id } == [ids[1], ids[2]])
        store.record("new", at: date + 4, limit: 20)
        #expect(ClipboardHistoryStore.loaded(url: url).items.map(\.text) == ["new", "", "a text", ""])
        for id in ids {
            #expect(FileManager.default.fileExists(atPath: store.imagesURL.appendingPathComponent("\(id).png").path), "\(id)")
        }
        let aside = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("clipboard-history-unreadable-") }
        #expect(aside.count == 1, "\(aside)")
        #expect(try aside.first.map { try Data(contentsOf: folder.appendingPathComponent($0)) } == written, "kept aside as it was")
        ClipboardHistoryStore.loaded(url: url).record("newer", at: date + 5, limit: 20)
        store.waitForWrites()
        #expect(FileManager.default.fileExists(atPath: store.imagesURL.appendingPathComponent("\(ids[0]).png").path))
        store.clear()
        store.waitForWrites()
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    static func damagedFile(_ url: URL) throws -> (ids: [String], written: Data) {
        let first = ClipboardHistoryStore.loaded(url: url)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        first.recordImage(Self.png(10, 10, shade: 0.2), at: date, limit: 20)
        first.record("a text", at: date + 1, limit: 20)
        first.recordImage(Self.png(10, 10, shade: 0.8), at: date + 2, limit: 20)
        let ids = first.items.compactMap { $0.image?.id }
        first.waitForWrites()
        var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var items = try #require(json["items"] as? [[String: Any]])
        items.insert(["text": 5], at: 1)
        json["items"] = items
        let written = try JSONSerialization.data(withJSONObject: json)
        try written.write(to: url)
        return (ids, written)
    }

    @Test func theItemsReadAreKeptWithoutAnotherCopy() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("clipboard-history.json")
        _ = try Self.damagedFile(url)
        let store = ClipboardHistoryStore.loaded(url: url)
        #expect(store.items.map(\.text) == ["", "a text", ""])
        store.waitForWrites()
        #expect(ClipboardHistoryStore.loaded(url: url).items.map(\.text) == ["", "a text", ""], "after a restart")
    }

    @Test func aFileThatCantBeMovedAsideIsNeverWrittenOver() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("clipboard-history.json")
        let (ids, written) = try Self.damagedFile(url)
        var fails = true
        let store = ClipboardHistoryStore(url: url, moveFile: { from, to in
            if fails { throw CocoaError(.fileWriteNoPermission) }
            try FileManager.default.moveItem(at: from, to: to)
        })
        store.waitForWrites()
        let date = Date(timeIntervalSince1970: 1_900_000_000)
        store.record("new", at: date, limit: 1)
        store.waitForWrites()
        #expect(try Data(contentsOf: url) == written, "not written over")
        for id in ids {
            #expect(FileManager.default.fileExists(atPath: store.imagesURL.appendingPathComponent("\(id).png").path), "\(id)")
        }
        fails = false
        store.record("newer", at: date + 1, limit: 20)
        store.waitForWrites()
        let aside = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("clipboard-history-unreadable-") }
        #expect(try aside.first.map { try Data(contentsOf: folder.appendingPathComponent($0)) } == written, "moved aside once it can be")
        #expect(ClipboardHistoryStore.loaded(url: url).items.map(\.text) == ["newer", "new"])
        for id in ids {
            #expect(FileManager.default.fileExists(atPath: store.imagesURL.appendingPathComponent("\(id).png").path), "\(id)")
        }
    }

    @Test func anUnreadableFileDeletesNoImage() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("clipboard-history.json")
        let first = ClipboardHistoryStore.loaded(url: url)
        first.recordImage(Self.png(10, 10), at: Date(), limit: 20)
        let id = try #require(first.items.first?.image?.id)
        first.waitForWrites()
        let damaged = Data(try Data(contentsOf: url).prefix(30))
        try damaged.write(to: url)
        let store = ClipboardHistoryStore.loaded(url: url)
        #expect(store.items.isEmpty)
        store.record("new", at: Date(), limit: 20)
        store.waitForWrites()
        #expect(FileManager.default.fileExists(atPath: store.imagesURL.appendingPathComponent("\(id).png").path))
        let aside = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasPrefix("clipboard-history-unreadable-") }
        #expect(try aside.first.map { try Data(contentsOf: folder.appendingPathComponent($0)) } == damaged)
    }

    static func png(_ width: Int, _ height: Int, shade: CGFloat = 0.5) -> ClipboardImage {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0)!
        for x in 0..<width { for y in 0..<height { bitmap.setColor(NSColor(deviceRed: shade, green: shade, blue: 1 - shade, alpha: 1), atX: x, y: y) } }
        return ClipboardImage(data: bitmap.representation(using: .png, properties: [:])!, width: width, height: height)
    }

    @Test func anImageCopiedIsKeptWithAThumbnailInFilesOfTheUsersOnly() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard) = Self.recorder(in: folder)
        pasteboard.copy("a text")
        #expect(recorder.poll(limit: 20) == .recorded)
        let shot = Self.png(400, 200)
        pasteboard.copy(image: shot)
        #expect(recorder.poll(limit: 20) == .recorded)
        let image = try #require(recorder.store.items.first?.image)
        #expect(image.width == 400 && image.height == 200 && image.bytes == shot.data.count)
        #expect(recorder.store.items.map(\.text) == ["", "a text"])
        #expect(recorder.store.imageData(image.id) == shot.data)
        let thumbnail = try #require(image.thumbnail)
        let thumb = try #require(NSBitmapImageRep(data: try Data(contentsOf: URL(fileURLWithPath: thumbnail))))
        #expect(thumb.pixelsWide == 96 && thumb.pixelsHigh == 48, "\(thumb.pixelsWide)×\(thumb.pixelsHigh)")
        recorder.store.waitForWrites()
        for file in [recorder.store.url.path, thumbnail, recorder.store.imagesURL.appendingPathComponent("\(image.id).png").path] {
            let mode = try FileManager.default.attributesOfItem(atPath: file)[.posixPermissions] as? Int
            #expect(mode == 0o600, "\(file): \(String(mode ?? 0, radix: 8))")
        }
        let folderMode = try FileManager.default.attributesOfItem(atPath: recorder.store.imagesURL.path)[.posixPermissions] as? Int
        #expect(folderMode == 0o700, "the images' folder: \(String(folderMode ?? 0, radix: 8))")
        #expect(recorder.store.imagesURL.lastPathComponent == "clipboard-history-images", "named after the list's file")
        #expect(try recorder.store.imagesURL.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(recorder.clipboardIsNewest, "the clipboard holds the newest copy still")
        let again = ClipboardHistoryStore.loaded(url: recorder.store.url)
        #expect(again.items.first?.image == image && again.items.count == 2)
    }

    @Test func theSameImageAgainMovesUpAndAnImageDroppedIsDeleted() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard) = Self.recorder(in: folder)
        let (first, second) = (Self.png(10, 10, shade: 0.2), Self.png(10, 10, shade: 0.8))
        pasteboard.copy(image: first)
        recorder.poll(limit: 2)
        pasteboard.copy(image: second)
        recorder.poll(limit: 2)
        pasteboard.copy(image: first)
        #expect(recorder.poll(limit: 2) == .recorded)
        #expect(recorder.store.items.count == 2, "each image once")
        let firstID = try #require(recorder.store.items.first?.image?.id)
        let secondID = try #require(recorder.store.items.last?.image?.id)
        pasteboard.copy("a text")
        recorder.poll(limit: 2)
        #expect(recorder.store.items.map(\.text) == ["a text", ""])
        #expect(recorder.store.imageData(secondID) == nil, "the oldest dropped beyond the limit")
        recorder.store.waitForWrites()
        let files = try FileManager.default.contentsOfDirectory(atPath: recorder.store.imagesURL.path).sorted()
        #expect(files == ["\(firstID)-thumb.png", "\(firstID).png"].sorted(), "\(files)")
        recorder.store.clear()
        recorder.store.waitForWrites()
        #expect(!FileManager.default.fileExists(atPath: recorder.store.imagesURL.path), "Clear deletes the images too")
    }

    @Test func anImageIsNeverRecordedWhereATextWouldntBe() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        var secure = false
        let (recorder, pasteboard) = Self.recorder(in: folder, secure: { secure })
        pasteboard.copy(image: Self.png(8, 8), types: ["public.png", "org.nspasteboard.ConcealedType"])
        #expect(recorder.poll(limit: 20) == .marked)
        secure = true
        pasteboard.copy(image: Self.png(8, 8))
        #expect(recorder.poll(limit: 20) == .secureInput)
        secure = false
        recorder.poll(limit: 20)
        let huge = ClipboardImage(data: Data(count: ClipboardHistoryImage.maxBytes + 1), width: 1, height: 1)
        pasteboard.copy(image: huge)
        #expect(recorder.poll(limit: 20) == .tooLong)
        #expect(!recorder.clipboardIsNewest, "an image not kept is never the newest")
        pasteboard.access = .asks
        pasteboard.copy(image: Self.png(8, 8))
        #expect(recorder.poll(limit: 20) == .notAllowed)
        #expect(recorder.store.items.isEmpty)
    }

    @Test func anImageThatCantBeWrittenIsNotKeptNorTheNewest() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard) = Self.recorder(in: folder)
        pasteboard.copy("a text")
        recorder.poll(limit: 20)
        #expect(recorder.clipboardIsNewest)
        recorder.store.waitForWrites()
        try Data().write(to: recorder.store.imagesURL)
        pasteboard.copy(image: Self.png(8, 8))
        #expect(recorder.poll(limit: 20) == .notSaved)
        #expect(!recorder.clipboardIsNewest, "the clipboard holds an image the history doesn't have")
        #expect(recorder.store.items.map(\.text) == ["a text"])
    }

    @Test func anImageWhoseFileIsGoneIsGoneFromTheList() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard) = Self.recorder(in: folder)
        pasteboard.copy(image: Self.png(8, 8))
        recorder.poll(limit: 20)
        pasteboard.copy("a text")
        recorder.poll(limit: 20)
        let id = try #require(recorder.store.items.last?.image?.id)
        try FileManager.default.removeItem(at: recorder.store.imagesURL.appendingPathComponent("\(id).png"))
        let again = ClipboardHistoryStore.loaded(url: recorder.store.url)
        #expect(again.items.map(\.text) == ["a text"], "read again at the next launch")
    }

    @Test func aLowerLimitDeletesTheImagesDropped() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard) = Self.recorder(in: folder)
        pasteboard.copy(image: Self.png(8, 8, shade: 0.1))
        recorder.poll(limit: 20)
        pasteboard.copy(image: Self.png(8, 8, shade: 0.9))
        recorder.poll(limit: 20)
        let (newer, older) = (try #require(recorder.store.items.first?.image?.id), try #require(recorder.store.items.last?.image?.id))
        recorder.store.trim(to: 1)
        recorder.store.waitForWrites()
        let files = try FileManager.default.contentsOfDirectory(atPath: recorder.store.imagesURL.path)
        #expect(files.allSatisfy { $0.hasPrefix(newer) } && !files.contains { $0.hasPrefix(older) }, "\(files)")
    }

    @Test func anImageMadeReadyLateGoesWhereItWasCopied() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard) = Self.recorder(in: folder)
        var held: (() -> Void)?
        recorder.imageWork = { prepare, done in held = { done(prepare()) } }
        pasteboard.copy(image: Self.png(8, 8))
        #expect(recorder.poll(limit: 20) == .imageQueued)
        pasteboard.copy("copied after the image")
        recorder.poll(limit: 20)
        held?()
        #expect(recorder.store.items.map(\.text) == ["copied after the image", ""], "\(recorder.store.items.map(\.text))")
        #expect(recorder.clipboardIsNewest, "the text is the clipboard's still, and the newest")
    }

    @Test func anImageMadeReadyAfterAClearIsNotKept() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (recorder, pasteboard) = Self.recorder(in: folder)
        var held: (() -> Void)?
        recorder.imageWork = { prepare, done in held = { done(prepare()) } }
        pasteboard.copy(image: Self.png(8, 8))
        #expect(recorder.poll(limit: 20) == .imageQueued)
        recorder.store.clear()
        held?()
        #expect(recorder.store.items.isEmpty, "Clear History meanwhile: not added after it")
        recorder.store.waitForWrites()
        let files = (try? FileManager.default.contentsOfDirectory(atPath: recorder.store.imagesURL.path)) ?? []
        #expect(files.isEmpty, "its files deleted: \(files)")
    }
}

extension ClipboardHistoryStore {
    static func loaded(url: URL) -> ClipboardHistoryStore {
        let store = ClipboardHistoryStore(url: url)
        store.waitForWrites()
        return store
    }
}
