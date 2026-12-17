import AllInOneIMETestSupport
import Foundation
import Testing
@testable import AllInOneIMECore

/// The review of 0.7.8's freeze audit, part C: a kept image chosen in ⌃V's clipboard-history panel inside a command goes
/// in as a screenshot. The session took its data from `ClipboardHistoryServices.imageData`, which on the Mac reads the
/// image's file (megabytes, maybe on a network home folder) on the session's thread, the main one. It goes in as before,
/// read from the file the shell names (`imageFile`) off the session's thread; `imageData` is never asked.
@Suite(.serialized)
struct AuditCReviewClipboardImageTests {
    /// The images the session handed to be read (`TextRecognizer.recognize`), each one's data.
    final class SeenImages: TextRecognizer, @unchecked Sendable {
        private let seen = Locked<[Data]>(initialState: [])
        var images: [Data] { seen.withLock { $0 } }

        func prepare(languages: [String]) async {}

        func recognize(image: Data, languages: [String]) async throws -> [RecognizedLine] {
            seen.withLock { $0.append(image) }
            return []
        }
    }

    @Test func aKeptImageIntoACommandIsReadFromItsFileOffTheSessionsThread() async throws {
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) + Data("a kept screenshot".utf8)
        let file = TestScratch.temporary("auditc-review-kept-image-\(UUID().uuidString).png")
        try png.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let asked = Locked(initialState: 0)
        let recognizer = SeenImages()
        await withInterfaceLanguage("en") {
            let host = ClipboardHistoryImageTests().host()
            host.session.services.recognizeText = recognizer
            host.session.services.clipboardHistory.imageData = { id in
                asked.withLock { $0 += 1 }
                return id == ClipboardHistoryImageTests.shot.id ? png : nil
            }
            host.session.services.clipboardHistory.imageFile = { id in id == ClipboardHistoryImageTests.shot.id ? file : nil }
            host.press(FakeHost.at)
            host.type("i")
            host.press(FakeHost.tab)
            host.press(FakeHost.controlV)
            host.press(FakeHost.down)
            host.press(FakeHost.enter)
            let attached = host.settle(timeout: 5) { host.composer.attachment != nil }
            #expect(attached, "the kept image never went into the command")
            #expect(host.imagesPasted.isEmpty)
            let read = host.settle(timeout: 5) { recognizer.images == [png] }
            #expect(read, "the image read as a screenshot: \(recognizer.images.map(\.count)) byte(s)")
            let calls = asked.withLock { $0 }
            #expect(calls == 0, "imageData asked \(calls) time(s): the image's file read on the session's thread")
        }
    }
}
