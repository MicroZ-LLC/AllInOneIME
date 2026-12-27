import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Foundation
import os
import Testing

@Suite(.serialized)
@MainActor
struct AuditCClipboardReaderTests {
    static func pasteboard() -> NSPasteboard {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.allinoneime.inputmethod.tests.auditc.\(UUID().uuidString)"))
        pasteboard.clearContents()
        return pasteboard
    }

    static func read<T: Sendable>(_ name: String, _ body: @escaping @Sendable (SystemClipboard) -> T) async -> T? {
        await ClipboardReader.read(within: 2) { body(SystemClipboard(name: NSPasteboard.Name(name))) }
    }

    @Test func aStringComesBackAsItsText() async throws {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("copied text", forType: .string)
        let name = pasteboard.name.rawValue
        let readText = await Self.read(name) { $0.text() }
        let text = try #require(readText, "not read in time")
        #expect(text == "copied text")
        let readTypes = await Self.read(name) { $0.types }
        let types = try #require(readTypes)
        #expect(types.contains(NSPasteboard.PasteboardType.string.rawValue), "\(types)")
        let readImage = await Self.read(name) { $0.image() }
        let image = try #require(readImage)
        #expect(image == nil, "a text read as an image")
    }

    @Test func anImageWrittenFirstComesBackAsItsImage() async throws {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        let png = ClipboardHistoryRecordingTests.png(12, 8).data
        pasteboard.setData(png, forType: .png)
        let name = pasteboard.name.rawValue
        let readImage = await Self.read(name) { $0.image() }
        let image = try #require(readImage, "not read in time")
        #expect(image?.data == png)
        #expect(image?.width == 12 && image?.height == 8, "\(String(describing: image?.width))×\(String(describing: image?.height))")
        let readText = await Self.read(name) { $0.text() }
        let text = try #require(readText)
        #expect(text == nil, "an image read as a text")
    }

    @Test(arguments: ClipboardRecorder.neverRecorded.sorted())
    func eachMarkerIsSeenAmongTheTypes(_ marker: String) async throws {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        let type = NSPasteboard.PasteboardType(marker)
        pasteboard.declareTypes([.string, type], owner: nil)
        pasteboard.setString("hunter2", forType: .string)
        pasteboard.setData(Data([1]), forType: type)
        let readTypes = await Self.read(pasteboard.name.rawValue) { $0.types }
        let types = try #require(readTypes, "not read in time")
        #expect(!Set(types).isDisjoint(with: ClipboardRecorder.neverRecorded), "\(marker): clipboard history wouldn't see it in \(types)")
        if !marker.contains(" ") { #expect(types.contains(marker), "\(marker) not among \(types)") }
    }

    @Test func aCopyFromAnotherDeviceIsNeverRead() async throws {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        let item = NSPasteboardItem()
        item.setString("from the iPhone", forType: .string)
        item.setData(Data([1]), forType: NSPasteboard.PasteboardType(SystemClipboard.remoteType))
        pasteboard.writeObjects([item])
        let name = pasteboard.name.rawValue
        let readText = await Self.read(name) { $0.text() }
        let text = try #require(readText, "not read in time")
        #expect(text == nil)
        let readImage = await Self.read(name) { $0.image() }
        let image = try #require(readImage)
        #expect(image == nil)
    }

    @Test func richTextAloneComesBackAsItsPlainText() async throws {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        let rich = NSAttributedString(string: "rich text")
        let rtf = try #require(rich.rtf(from: NSRange(location: 0, length: rich.length), documentAttributes: [:]))
        pasteboard.setData(rtf, forType: .rtf)
        let readText = await Self.read(pasteboard.name.rawValue) { $0.text() }
        let text = try #require(readText, "not read in time")
        #expect(text?.trimmingCharacters(in: .whitespacesAndNewlines) == "rich text", "\(String(describing: text))")
    }

    @Test func readingOffTheMainThreadWhileItIsWrittenNeverCrashes() async throws {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        let name = pasteboard.name.rawValue
        let end = Date().addingTimeInterval(1), limit = end.addingTimeInterval(9)
        let reads = OSAllocatedUnfairLock(initialState: 0), written = OSAllocatedUnfairLock(initialState: false)
        let reader = Task.detached {
            while !written.withLock({ $0 }), Date() < limit {
                _ = await ClipboardReader.read(within: 1) { SystemClipboard(name: NSPasteboard.Name(name)).text() }
                _ = await ClipboardReader.read(within: 1) { SystemClipboard(name: NSPasteboard.Name(name)).types }
                _ = await ClipboardReader.read(within: 1) { SystemClipboard(name: NSPasteboard.Name(name)).image() }
                reads.withLock { $0 += 3 }
            }
        }
        let png = ClipboardHistoryRecordingTests.png(16, 16).data
        var snapshots: [Task<Void, Never>] = []
        var round = 0
        while Date() < end || (Date() < limit && (round < 30 || reads.withLock { $0 } < 30)) {
            round += 1
            pasteboard.clearContents()
            if round.isMultiple(of: 3) {
                let item = NSPasteboardItem()
                item.setData(png, forType: .png)
                item.setString("round \(round)", forType: .html)
                pasteboard.writeObjects([item])
            } else {
                pasteboard.setString("round \(round)", forType: .string)
            }
            _ = pasteboard.types
            _ = pasteboard.string(forType: .string)
            _ = pasteboard.pasteboardItems?.first?.types
            if round.isMultiple(of: 5) {
                snapshots.append(Task { @MainActor in
                    _ = await ClipboardSnapshot.take(NSPasteboard(name: NSPasteboard.Name(name)), access: .allowed, within: 1)
                })
            }
            try await Task.sleep(for: .milliseconds(1))
        }
        written.withLock { $0 = true }
        for snapshot in snapshots { await snapshot.value }
        await reader.value
        let read = reads.withLock { $0 }
        #expect(read >= 30, "only \(read) reads in ten seconds")
        #expect(round >= 30, "only \(round) writes in ten seconds")

        pasteboard.clearContents()
        pasteboard.setString("after it all", forType: .string)
        let readText = await Self.read(name) { $0.text() }
        let text = try #require(readText, "not read in time")
        #expect(text == "after it all")
    }

    @Test func aReadRunsOffTheCallingThreadOneAtATime() async {
        let onMain = await ClipboardReader.read(within: 2) { Thread.isMainThread }
        #expect(onMain == false, "run on the main thread, or not in time")
        let inside = Locked(initialState: (now: 0, most: 0))
        async let first = ClipboardReader.read(within: 2) { Self.overlapping(inside) }
        async let second = ClipboardReader.read(within: 2) { Self.overlapping(inside) }
        let both = await (first, second)
        #expect(both.0 == true && both.1 == true, "not read in time")
        #expect(inside.withLock { $0.most } == 1, "two bodies ran at once")
    }

    nonisolated static func overlapping(_ inside: Locked<(now: Int, most: Int)>) -> Bool {
        inside.withLock {
            $0.now += 1
            $0.most = max($0.most, $0.now)
        }
        usleep(20_000)
        inside.withLock { $0.now -= 1 }
        return true
    }

    @Test func aReadNotDoneWithinItsLimitIsNil() async {
        let gate = AuditCGate()
        let finished = Locked(initialState: false)
        let asked = Date()
        let value = await ClipboardReader.read(within: 0.05) {
            gate.wait()
            finished.withLock { $0 = true }
            return 1
        }
        let waited = Date().timeIntervalSince(asked)
        gate.open()
        #expect(value == nil)
        #expect(waited < 1, "waited \(waited) s for a read given 0.05 s")
        #expect(await AuditCWait.eventually { finished.withLock { $0 } }, "the body didn't go on")
        let again = await ClipboardReader.read(within: 2) { 2 }
        #expect(again == 2)
    }
}
