import AllInOneIMEMac
import AppKit
import Foundation
import Testing

@MainActor
struct ClipboardSnapshotTests {
    final class CountingProvider: NSObject, NSPasteboardItemDataProvider {
        private(set) var reads = 0

        func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
            reads += 1
            item.setString("what the user copied", forType: type)
        }
    }

    static func copied(through provider: CountingProvider, remote: Bool = false) -> NSPasteboard {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.allinoneime.inputmethod.tests.snapshot.\(UUID().uuidString)"))
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        if remote { item.setData(Data(), forType: NSPasteboard.PasteboardType(SystemClipboard.remoteType)) }
        item.setDataProvider(provider, forTypes: [.string])
        pasteboard.writeObjects([item])
        return pasteboard
    }

    @Test(arguments: [ClipboardAccess.denied, .asks, .notListed])
    func nothingIsReadWithoutAllow(_ access: ClipboardAccess) {
        let provider = CountingProvider()
        let pasteboard = Self.copied(through: provider)
        defer { pasteboard.releaseGlobally() }
        #expect(ClipboardSnapshot.take(pasteboard, access: access) == nil)
        #expect(provider.reads == 0)
        let snapshot = ClipboardSnapshot.take(pasteboard, access: .allowed)
        #expect(provider.reads > 0 && snapshot?.items.count == 1)
    }

    @Test func aUniversalClipboardCopyIsNeverRead() async {
        let provider = CountingProvider()
        let pasteboard = Self.copied(through: provider, remote: true)
        defer { pasteboard.releaseGlobally() }
        #expect(!ClipboardSnapshot.canTake(pasteboard, access: .allowed))
        #expect(ClipboardSnapshot.take(pasteboard, access: .allowed) == nil)
        #expect(await ClipboardSnapshot.take(pasteboard, access: .allowed, within: 1) == nil)
        #expect(provider.reads == 0)

        pasteboard.clearContents()
        pasteboard.setString("copied here", forType: .string)
        #expect(ClipboardSnapshot.canTake(pasteboard, access: .allowed))
        let snapshot = await ClipboardSnapshot.take(pasteboard, access: .allowed, within: 1)
        #expect(snapshot?.items.map { $0.map(\.type) } == [[.string]])
    }

    @Test func withAllowItIsKeptAndPutBack() throws {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("com.allinoneime.inputmethod.tests.snapshot.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        let html = NSPasteboard.PasteboardType.html, plain = NSPasteboard.PasteboardType.string
        let first = NSPasteboardItem(), second = NSPasteboardItem()
        first.setString("<b>bold</b>", forType: html)
        first.setString("bold", forType: plain)
        second.setString("second", forType: plain)
        pasteboard.clearContents()
        pasteboard.writeObjects([first, second])

        let snapshot = try #require(ClipboardSnapshot.take(pasteboard, access: .allowed))
        #expect(snapshot.items.map { $0.map(\.type) } == [[html, plain], [plain]])
        pasteboard.clearContents()
        pasteboard.setString("ours", forType: plain)
        snapshot.restore(to: pasteboard)
        let items = pasteboard.pasteboardItems ?? []
        #expect(items.map(\.types) == [[html, plain], [plain]])
        #expect(items.map { $0.string(forType: plain) } == ["bold", "second"])
        #expect(items.first?.string(forType: html) == "<b>bold</b>")
    }
}
