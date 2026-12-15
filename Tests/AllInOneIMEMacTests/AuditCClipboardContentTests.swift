import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Foundation
import Testing

/// ⌃V in a draft read the clipboard's text or image data on the main thread (H13: `clipboardContent(NSPasteboard.general)`
/// from InputController's `.readClipboard`): a slow app's copy, or a large image, held typing. Now
/// `SystemClipboard.content(imageData:)`, which the input method runs through `ClipboardReader` off the main thread, by
/// the same rules (the access checked by the caller, on the main thread): a password manager's or clipboard tool's mark
/// gives nothing; the text first; else the PNG's or TIFF's data (none read where `imageData` is false). On pasteboards of
/// the test's own, released after.
@Suite(.serialized)
@MainActor
struct AuditCClipboardContentTests {
    /// A pasteboard of the test's own, empty.
    static func pasteboard() -> NSPasteboard {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.allinoneime.inputmethod.tests.auditc.\(UUID().uuidString)"))
        pasteboard.clearContents()
        return pasteboard
    }

    static func content(_ pasteboard: NSPasteboard, imageData: Bool = true) -> ClipboardContent {
        SystemClipboard(name: pasteboard.name).content(imageData: imageData)
    }

    @Test func aTextIsItsText() {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("a message to answer", forType: .string)
        #expect(Self.content(pasteboard) == .text("a message to answer"))
    }

    /// An image with a text beside it (a caption, an app's alt text): the text, as before.
    @Test func theTextComesFirst() {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        let item = NSPasteboardItem()
        item.setData(ClipboardHistoryRecordingTests.png(4, 4).data, forType: .png)
        item.setString("caption", forType: .string)
        pasteboard.writeObjects([item])
        #expect(Self.content(pasteboard) == .text("caption"))
    }

    @Test func aPNGIsItsData() {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        let png = ClipboardHistoryRecordingTests.png(12, 8).data
        pasteboard.setData(png, forType: .png)
        #expect(Self.content(pasteboard) == .image(png))
    }

    /// A TIFF (a copy from Preview, an older app): an image of it.
    @Test func aTIFFIsAnImage() throws {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        let tiff = try #require(NSBitmapImageRep(data: ClipboardHistoryRecordingTests.png(12, 8).data)?.tiffRepresentation)
        pasteboard.setData(tiff, forType: .tiff)
        let content = Self.content(pasteboard)
        guard case let .image(data) = content else {
            Issue.record("not an image: \(content)")
            return
        }
        let image = try #require(NSBitmapImageRep(data: data), "its data isn't an image")
        #expect(image.pixelsWide == 12 && image.pixelsHigh == 8, "\(image.pixelsWide)×\(image.pixelsHigh)")
    }

    /// ⌃V's look ahead (`peekClipboard`): that there is an image, nothing of it read.
    @Test func withoutImageDataNothingOfTheImageIsRead() {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setData(ClipboardHistoryRecordingTests.png(12, 8).data, forType: .png)
        #expect(Self.content(pasteboard, imageData: false) == .image(Data()))
        pasteboard.clearContents()
        pasteboard.setString("text", forType: .string)
        #expect(Self.content(pasteboard, imageData: false) == .text("text"), "a text is read all the same")
    }

    /// What password managers and clipboard tools mark is left alone, as `@reply`'s ⌃V left it (the hidden list
    /// `clipboardContent` had), written as those apps write it.
    @Test(arguments: ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "com.agilebits.onepassword",
                      "de.petermaurer.TransientPasteboardType", "com.typeit4me.clipping", "Pasteboard generator type",
                      "net.antelle.keeweb"])
    func aMarkedCopyIsNothing(_ marker: String) {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        let type = NSPasteboard.PasteboardType(marker)
        pasteboard.declareTypes([.string, type], owner: nil)
        pasteboard.setString("hunter2", forType: .string)
        pasteboard.setData(Data([1]), forType: type)
        #expect(Self.content(pasteboard) == .none, "\(marker)")
    }

    @Test func nothingCopiedIsNothing() {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        #expect(Self.content(pasteboard) == .none)
    }

    /// Rich text alone: its text, as NSPasteboard's string gave it.
    @Test func richTextAloneIsItsText() throws {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        let rich = NSAttributedString(string: "rich text")
        let rtf = try #require(rich.rtf(from: NSRange(location: 0, length: rich.length), documentAttributes: [:]))
        pasteboard.setData(rtf, forType: .rtf)
        let content = Self.content(pasteboard)
        guard case let .text(text) = content else {
            Issue.record("not a text: \(content)")
            return
        }
        #expect(text.trimmingCharacters(in: .whitespacesAndNewlines) == "rich text", "\(text)")
    }

    /// Read on the reader's queue, as the input method reads it.
    @Test func itIsReadOffTheMainThroughTheReader() async {
        let pasteboard = Self.pasteboard()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("read off the main thread", forType: .string)
        let name = pasteboard.name.rawValue
        let content = await ClipboardReader.read(within: 2) { SystemClipboard(name: NSPasteboard.Name(name)).content() }
        #expect(content == .text("read off the main thread"))
    }

    // MARK: - The input method's read (from its sources: its executable target can't be linked into a test)

    /// ⌃V's read and look ahead no longer read the general pasteboard on the main thread.
    @Test func theInputMethodNoLongerReadsItOnTheMainThread() throws {
        let controller = try AuditCSource.code("Sources/AllInOneIME/InputController.swift")
        #expect(!controller.contains("clipboardContent(NSPasteboard.general"), "⌃V reads the clipboard on the main thread")
    }

    /// Somewhere the input method (or its library) reads the content through `ClipboardReader`.
    @Test func theContentIsReadThroughTheReader() throws {
        var readers: [String] = []
        for folder in ["Sources/AllInOneIME", "Sources/AllInOneIMEMac"] {
            let files = try FileManager.default.contentsOfDirectory(atPath: AuditCSource.root.appendingPathComponent(folder).path)
            for file in files.sorted() where file.hasSuffix(".swift") {
                let code = try AuditCSource.code("\(folder)/\(file)")
                for start in AuditCSource.positions(of: "ClipboardReader.read(", in: code) {
                    let block = try AuditCSource.block(code, from: start)
                    if block.contains("content(") { readers.append(file) }
                }
            }
        }
        #expect(!readers.isEmpty, "no ClipboardReader.read reads SystemClipboard's content(imageData:)")
    }
}
