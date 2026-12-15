import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Foundation
import Testing

/// The clipboard is never read through AppKit's shared `NSPasteboard` object off the main thread: two threads using it at
/// once crashed (SIGSEGV, or an NSException in -[NSPasteboard _updateTypeCacheIfNeeded]), and clipboard history and
/// TerminalPaste's snapshot read it off the main thread. Reads off it go through `ClipboardReader` (one serial queue,
/// never the caller's thread, given up at a time limit) and `SystemClipboard(name:)`, whose types, text and image come
/// through a connection of its own (Carbon's Pasteboard Manager), as `ClipboardSnapshot.take(_:access:within:)`'s do.
/// On pasteboards of the test's own, released after.
@Suite(.serialized)
@MainActor
struct AuditCClipboardReaderTests {
    /// A pasteboard of the test's own, empty.
    static func pasteboard() -> NSPasteboard {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.allinoneime.inputmethod.tests.auditc.\(UUID().uuidString)"))
        pasteboard.clearContents()
        return pasteboard
    }

    /// What `body` reads of the pasteboard named `name` through `SystemClipboard(name:)`, on the reader's queue; nil: not
    /// read within two seconds.
    static func read<T: Sendable>(_ name: String, _ body: @escaping @Sendable (SystemClipboard) -> T) async -> T? {
        await ClipboardReader.read(within: 2) { body(SystemClipboard(name: NSPasteboard.Name(name))) }
    }

    // MARK: - What SystemClipboard(name:) reads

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

    /// An image copied (its PNG the first type) comes back as it was, with its size.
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

    /// Each marker clipboard history never records (a password manager's, a clipboard tool's, a file) is seen among the
    /// types: as the app wrote it (a UTI), and the legacy names too ("Pasteboard generator type", which the Pasteboard
    /// Manager lists as a `dyn.` type, NSPasteboard by its name), or a password copied in such an app would be recorded.
    @Test(arguments: ClipboardRecorder.neverRecorded.sorted())
    func eachMarkerIsSeenAmongTheTypes(_ marker: String) async throws {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        let type = NSPasteboard.PasteboardType(marker)
        // The way the apps that mark write it (an NSPasteboardItem refuses a type that isn't a UTI).
        pasteboard.declareTypes([.string, type], owner: nil)
        pasteboard.setString("hunter2", forType: .string)
        pasteboard.setData(Data([1]), forType: type)
        let readTypes = await Self.read(pasteboard.name.rawValue) { $0.types }
        let types = try #require(readTypes, "not read in time")
        #expect(!Set(types).isDisjoint(with: ClipboardRecorder.neverRecorded), "\(marker): clipboard history wouldn't see it in \(types)")
        if !marker.contains(" ") { #expect(types.contains(marker), "\(marker) not among \(types)") }
    }

    /// Copied on an iPhone or another Mac (Universal Clipboard): its text nor its image read (fetched over the network).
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

    /// Rich text without its plain text alongside comes back as its plain text, as NSPasteboard's string gave it (the
    /// Pasteboard Manager offers it as RTF and UTF-16 only).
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

    // MARK: - Read off the main thread while it is written on it

    /// About a second of reads through the reader (SystemClipboard(name:)'s text, types and image, and TerminalPaste's
    /// snapshot) while the main thread keeps clearing, writing and reading the same pasteboard with NSPasteboard: what
    /// crashed the process when both went through NSPasteboard's shared object. It must not crash; the reads still read.
    @Test func readingOffTheMainThreadWhileItIsWrittenNeverCrashes() async throws {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        let name = pasteboard.name.rawValue
        let end = Date().addingTimeInterval(1)
        let reader = Task.detached { () -> Int in
            var reads = 0
            while Date() < end {
                _ = await ClipboardReader.read(within: 1) { SystemClipboard(name: NSPasteboard.Name(name)).text() }
                _ = await ClipboardReader.read(within: 1) { SystemClipboard(name: NSPasteboard.Name(name)).types }
                _ = await ClipboardReader.read(within: 1) { SystemClipboard(name: NSPasteboard.Name(name)).image() }
                reads += 3
            }
            return reads
        }
        let png = ClipboardHistoryRecordingTests.png(16, 16).data
        var snapshots: [Task<Void, Never>] = []
        var round = 0
        while Date() < end {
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
        for snapshot in snapshots { await snapshot.value }
        let reads = await reader.value
        #expect(reads >= 30, "only \(reads) reads in a second")
        #expect(round >= 30, "only \(round) writes in a second")

        pasteboard.clearContents()
        pasteboard.setString("after it all", forType: .string)
        let readText = await Self.read(name) { $0.text() }
        let text = try #require(readText, "not read in time")
        #expect(text == "after it all")
    }

    // MARK: - ClipboardReader

    /// The body runs off the thread that asks (here the main one), one at a time on its one queue.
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

    /// Counts the bodies running at once while this one runs (20 ms).
    nonisolated static func overlapping(_ inside: Locked<(now: Int, most: Int)>) -> Bool {
        inside.withLock {
            $0.now += 1
            $0.most = max($0.most, $0.now)
        }
        usleep(20_000)
        inside.withLock { $0.now -= 1 }
        return true
    }

    /// A body not done within the limit: nil then, never waited for past it; the body goes on by itself, and the reader
    /// reads again after it.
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
