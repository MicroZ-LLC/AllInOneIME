import AllInOneIMETestSupport
import AllInOneIMECore
import AllInOneIMEMac
import AppKit
import Foundation
import Testing

struct ImagePreviewTests {
    typealias Layout = ImagePreviewLayout

    static let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)

    @Test func theRowUnderThePointerWinsThenTheChosenRowThenNone() {
        let images: Set<Int> = [0, 2, 3]
        let isImage = { images.contains($0) }
        #expect(Layout.row(hovered: 2, chosen: 0, isImage: isImage) == 2, "pointing at an image row: its image, whatever is chosen")
        #expect(Layout.row(hovered: 1, chosen: 3, isImage: isImage) == 3, "pointing at a text row: the chosen row's image")
        #expect(Layout.row(hovered: nil, chosen: 0, isImage: isImage) == 0, "the pointer off the rows: the chosen row's image")
        #expect(Layout.row(hovered: nil, chosen: 1, isImage: isImage) == nil, "a text row chosen: none")
        #expect(Layout.row(hovered: 4, chosen: 1, isImage: isImage) == nil, "text rows pointed at and chosen: none")
        #expect(Layout.row(hovered: nil, chosen: nil, isImage: isImage) == nil)
    }

    static func shown(hovered: Int?, chosen: Int?, showing: Bool = true) -> Layout.Shown? {
        let panel = CGRect(x: 300, y: 400, width: 320, height: 160)
        let state = showing ? Layout.Panel(frame: panel, hovered: hovered, chosen: chosen, visible: screen, scale: 2) : nil
        return Layout.shown(state, inset: 6) { index in
            [0: CGSize(width: 800, height: 400), 2: CGSize(width: 300, height: 600)][index]
                .map { Layout.ImageRow(pixels: $0, top: panel.maxY - 6 - CGFloat(index) * 40) }
        }
    }

    @Test func whatShowsFollowsThePointerAndTheChoiceAndGoesWithThePanel() throws {
        let chosen = try #require(Self.shown(hovered: nil, chosen: 0))
        #expect(chosen.row == 0 && chosen.imageSize == CGSize(width: 360, height: 180))
        #expect(chosen.frame == CGRect(x: 628, y: 554 - 192, width: 372, height: 192), "\(chosen.frame)")
        let pointed = try #require(Self.shown(hovered: 2, chosen: 0))
        #expect(pointed.row == 2 && pointed.imageSize == CGSize(width: 150, height: 300), "the row pointed at wins")
        #expect(pointed.frame.maxY == CGFloat(554 - 80), "its top at the row's: it moves with the row (\(pointed.frame))")
        #expect(Self.shown(hovered: 1, chosen: 2)?.row == 2, "a text row pointed at: the chosen one's")
        #expect(Self.shown(hovered: 1, chosen: 1) == nil, "a text row pointed at and chosen: none")
        #expect(Self.shown(hovered: 2, chosen: 0, showing: false) == nil, "the panel hidden: none")
    }

    @Test func itsSizeIsAtMost360PointsNeverLargerThanTheImageItsShapeKept() {
        let screenshot = Layout.size(pixels: CGSize(width: 6016, height: 3384), scale: 2)
        #expect(screenshot == CGSize(width: 360, height: 203), "\(screenshot)")
        #expect(Layout.size(pixels: CGSize(width: 400, height: 200), scale: 2) == CGSize(width: 200, height: 100))
        #expect(Layout.size(pixels: CGSize(width: 120, height: 90), scale: 1) == CGSize(width: 120, height: 90))
        #expect(Layout.size(pixels: CGSize(width: 400, height: 200), scale: 1) == CGSize(width: 360, height: 180))
        #expect(Layout.size(pixels: CGSize(width: 900, height: 2400), scale: 2) == CGSize(width: 135, height: 360))
        #expect(Layout.size(pixels: CGSize(width: 8000, height: 2), scale: 2) == CGSize(width: 360, height: 1))
        #expect(Layout.size(pixels: .zero, scale: 2) == .zero)
        for (width, height, scale) in [(6016.0, 3384.0, 2.0), (1000, 3000, 1), (720, 720, 2), (5, 1999, 2), (333, 777, 3)] {
            let size = Layout.size(pixels: CGSize(width: width, height: height), scale: scale)
            #expect(max(size.width, size.height) <= Layout.maxSide)
            #expect(size.width <= max((width / scale).rounded(), 1) && size.height <= max((height / scale).rounded(), 1), "never upscaled")
            let factor = min(1, Layout.maxSide / max(width / scale, height / scale))
            #expect(abs(size.width - width / scale * factor) <= 0.5 || size.width == 1, "\(size) for \(width) × \(height)")
            #expect(abs(size.height - height / scale * factor) <= 0.5 || size.height == 1, "\(size) for \(width) × \(height)")
        }
    }

    @Test func itGoesOnThePanelsRightItsTopAtTheRows() throws {
        let panel = CGRect(x: 200, y: 300, width: 320, height: 200)
        let placed = try #require(Layout.frame(image: CGSize(width: 288, height: 148), inset: 6, panel: panel, rowTop: 480, visible: Self.screen))
        #expect(placed.image == CGSize(width: 288, height: 148), "at its size where it fits")
        #expect(placed.frame == CGRect(x: panel.maxX + 8, y: 480 - 160, width: 300, height: 160))
    }

    @Test func smallerOnTheRightWhereItDoesntFitThere() throws {
        let panel = CGRect(x: 900, y: 300, width: 320, height: 200)
        let placed = try #require(Layout.frame(image: CGSize(width: 360, height: 203), inset: 6, panel: panel, rowTop: 480, visible: Self.screen))
        #expect(placed.image == CGSize(width: 200, height: 113), "\(placed.image)")
        #expect(placed.frame == CGRect(x: 1228, y: 480 - 125, width: 212, height: 125), "\(placed.frame)")
        let narrow = try #require(Layout.frame(image: CGSize(width: 360, height: 203), inset: 6,
                                               panel: CGRect(x: 952, y: 300, width: 300, height: 200), rowTop: 480, visible: Self.screen))
        #expect(narrow.image == CGSize(width: 168, height: 95) && narrow.frame.minX == 1260, "\(narrow)")
        let tall = try #require(Layout.frame(image: CGSize(width: 135, height: 360), inset: 6,
                                             panel: CGRect(x: 1000, y: 300, width: 320, height: 200), rowTop: 480, visible: Self.screen))
        #expect(tall.image == CGSize(width: 100, height: 267) && tall.frame.minX == 1328, "\(tall)")
    }

    @Test func onTheLeftOnlyWhereEven160PointsDontFitOnTheRight() throws {
        let edge = CGRect(x: 1100, y: 300, width: 330, height: 200)
        let left = try #require(Layout.frame(image: CGSize(width: 288, height: 148), inset: 6, panel: edge, rowTop: 480, visible: Self.screen))
        #expect(left.image == CGSize(width: 288, height: 148) && left.frame == CGRect(x: 1100 - 8 - 300, y: 320, width: 300, height: 160))
        let square = CGSize(width: 360, height: 360)
        let at160 = try #require(Layout.frame(image: square, inset: 6, panel: CGRect(x: 1000, y: 300, width: 260, height: 200), rowTop: 480,
                                              visible: Self.screen))
        #expect(at160.image == CGSize(width: 160, height: 160) && at160.frame.minX == 1268, "\(at160)")
        let at159 = try #require(Layout.frame(image: square, inset: 6, panel: CGRect(x: 1000, y: 300, width: 261, height: 200), rowTop: 480,
                                              visible: Self.screen))
        #expect(at159.image == square && at159.frame.maxX == 1000 - 8, "\(at159)")
        let wide = CGRect(x: 250, y: 300, width: 1188, height: 200)
        let squeezed = try #require(Layout.frame(image: CGSize(width: 360, height: 203), inset: 6, panel: wide, rowTop: 480, visible: Self.screen))
        #expect(squeezed.image == CGSize(width: 230, height: 130), "\(squeezed.image)")
        #expect(squeezed.frame == CGRect(x: 0, y: 480 - 142, width: 242, height: 142), "\(squeezed.frame)")
    }

    @Test func noneWithoutRoomOnEitherSide() {
        let wide = CGRect(x: 100, y: 300, width: 1200, height: 200)
        #expect(Layout.frame(image: CGSize(width: 288, height: 148), inset: 6, panel: wide, rowTop: 480, visible: Self.screen) == nil)
        #expect(Layout.frame(image: CGSize(width: 150, height: 100), panel: CGRect(x: 148, y: 0, width: 1144, height: 100), rowTop: 90,
                             visible: Self.screen) == nil)
        let small = CGRect(x: 0, y: 0, width: 600, height: 300)
        #expect(Layout.frame(image: CGSize(width: 188, height: 308), inset: 6, panel: CGRect(x: 100, y: 0, width: 100, height: 100), rowTop: 90,
                             visible: small) == nil, "taller than the screen")
    }

    @Test func movedOntoTheScreenUpOrDown() throws {
        let visible = CGRect(x: 0, y: 40, width: 1440, height: 835)
        let low = try #require(Layout.frame(image: CGSize(width: 300, height: 200), panel: CGRect(x: 100, y: 40, width: 320, height: 120),
                                            rowTop: 150, visible: visible)).frame
        #expect(low.minY == visible.minY && low.minX == 428)
        let high = try #require(Layout.frame(image: CGSize(width: 300, height: 200), panel: CGRect(x: 100, y: 700, width: 320, height: 200),
                                             rowTop: 900, visible: visible)).frame
        #expect(high.maxY == visible.maxY)
    }

    @Test func onTheOwnersScreenItStaysOnTheRightSmallerWhereItMust() throws {
        let visible = CGRect(x: 0, y: 0, width: 1280, height: 799)
        var (right, smaller, left) = (0, 0, 0)
        for x in stride(from: 0.0, through: 1280 - 360, by: 10) {
            let panel = CGRect(x: x, y: 300, width: 360, height: 240)
            let state = Layout.Panel(frame: panel, hovered: nil, chosen: 0, visible: visible, scale: 2)
            let screenshot = Layout.ImageRow(pixels: CGSize(width: 2560, height: 1664), top: panel.maxY - 6)
            let shown = try #require(Layout.shown(state, inset: 6) { $0 == 0 ? screenshot : nil }, "none beside the panel at \(x)")
            let image = shown.imageSize
            #expect(shown.frame.size == CGSize(width: image.width + 12, height: image.height + 12))
            #expect(abs(image.height - image.width * 1664 / 2560) <= 0.5, "its shape kept: \(image)")
            #expect(!shown.frame.intersects(panel) && visible.contains(shown.frame), "\(shown.frame) by \(panel)")
            let room = visible.maxX - panel.maxX - Layout.gap - 12
            if room >= Layout.minSide {
                #expect(shown.frame.minX == panel.maxX + Layout.gap, "on the right while it fits there at 160 pt: \(shown.frame) by \(panel)")
                #expect(image.width == min(360, room.rounded(.down)), "as large as the room there allows, 360 pt at most: \(image)")
                if image.width < 360 { smaller += 1 } else { right += 1 }
            } else {
                #expect(shown.frame.maxX == panel.minX - Layout.gap && image.width == 360, "on the left at its size: \(shown.frame)")
                left += 1
            }
            #expect(shown.frame.maxY == panel.maxY - 6, "its top at the row's")
        }
        #expect(right > 0 && smaller > 0 && left > 0, "\(right) on the right, \(smaller) smaller there, \(left) on the left")
    }

    @Test func neverOverThePanelAndAlwaysOnTheScreen() {
        let visible = CGRect(x: -1280, y: 25, width: 1280, height: 775)
        let (size, inset) = (CGSize(width: 360, height: 200), CGFloat(6))
        let least = Layout.minSide + 2 * inset + Layout.gap
        var (placed, right, smaller) = (0, 0, 0)
        for x in stride(from: visible.minX, through: visible.maxX - 280, by: 37) {
            for y in stride(from: visible.minY, through: visible.maxY - 140, by: 53) {
                for width in [280.0, 520, 900] where x + width <= visible.maxX {
                    let panel = CGRect(x: x, y: y, width: width, height: 140)
                    let (roomRight, roomLeft) = (visible.maxX - panel.maxX, panel.minX - visible.minX)
                    guard let (image, frame) = Layout.frame(image: size, inset: inset, panel: panel, rowTop: panel.maxY - 6, visible: visible) else {
                        #expect(roomRight < least && roomLeft < least, "\(panel)")
                        continue
                    }
                    placed += 1
                    #expect(!frame.intersects(panel), "over the panel: \(frame) \(panel)")
                    #expect(visible.contains(frame), "off the screen: \(frame)")
                    #expect(frame.size == CGSize(width: image.width + 2 * inset, height: image.height + 2 * inset))
                    if roomRight >= least {
                        #expect(frame.minX == panel.maxX + 8, "\(frame) by \(panel)")
                        right += 1
                    } else {
                        #expect(frame.maxX == panel.minX - 8, "\(frame) by \(panel)")
                    }
                    #expect(image == size || (max(image.width, image.height) >= Layout.minSide && abs(image.height - image.width * 200 / 360) <= 0.5),
                            "\(image)")
                    if image != size { smaller += 1 }
                    #expect(frame.maxY == panel.maxY - 6 || frame.minY == visible.minY)
                }
            }
        }
        #expect(placed > 100 && right > 50 && smaller > 10, "\(placed) placed, \(right) on the right, \(smaller) smaller")
    }

    static func png(_ width: Int, _ height: Int, in folder: URL, name: String = UUID().uuidString) throws -> URL {
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                                   bytesPerRow: 0, bitsPerPixel: 0))
        for x in stride(from: 0, to: width, by: 7) { bitmap.setColor(.systemTeal, atX: x, y: x % height) }
        let url = folder.appendingPathComponent(name + ".png")
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: url)
        return url
    }

    static func folder() throws -> URL {
        let folder = TestScratch.temporary("image-preview-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    @MainActor static func wait(until condition: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(5)
        while !condition(), Date() < deadline { try await Task.sleep(for: .milliseconds(5)) }
    }

    @MainActor @Test func theImageIsDecodedAtTheSizeDrawnOffTheMainThread() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try Self.png(1600, 800, in: folder)
        let images = ImagePreviewImages()
        let threads = Threads()
        images.decode = { key in
            threads.add(Thread.isMainThread)
            return ImagePreviewImages.thumbnail(key)
        }
        let key = ImagePreviewImages.Key(file: file, pixels: 720)
        let got = Handed()
        #expect(images.image(key) { got.images.append($0) } == nil, "not in yet: nothing at once, the key never waits")
        try await Self.wait { !got.images.isEmpty }
        let image = got.images.first
        #expect(got.images.count == 1 && image?.width == 720 && image?.height == 360,
                "decoded at the size drawn: \(image.map { "\($0.width) × \($0.height)" } ?? "none")")
        #expect(threads.onMain == [false], "off the main thread")
        #expect(images.image(key) { _ in Issue.record("in already: handed back at once") }?.width == 720, "kept while the panel shows")
        #expect(threads.onMain.count == 1, "not decoded again")
        let smallFile = try Self.png(300, 200, in: folder)
        let small = ImagePreviewImages.thumbnail(ImagePreviewImages.Key(file: smallFile, pixels: 720))
        #expect(small?.width == 300 && small?.height == 200)
    }

    @MainActor @Test func aResultNoLongerWantedIsNeverShown() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (first, second) = (try Self.png(64, 32, in: folder), try Self.png(32, 64, in: folder))
        let images = ImagePreviewImages()
        let gate = DispatchSemaphore(value: 0)
        let threads = Threads()
        images.decode = { key in
            threads.add(Thread.isMainThread)
            if key.file == first { gate.wait() }
            return ImagePreviewImages.thumbnail(key)
        }
        let shown = Handed()
        _ = images.image(ImagePreviewImages.Key(file: first, pixels: 64)) { _ in shown.files.append(first) }
        try await Self.wait { threads.onMain.count == 1 }
        _ = images.image(ImagePreviewImages.Key(file: second, pixels: 64)) { _ in shown.files.append(second) }
        gate.signal()
        try await Self.wait { !shown.files.isEmpty }
        try await Task.sleep(for: .milliseconds(50))
        #expect(shown.files == [second], "only the row's image now: \(shown.files.map(\.lastPathComponent))")
        #expect(threads.onMain == [false, false], "each decoded once, off the main thread")

        let kept = images.image(ImagePreviewImages.Key(file: first, pixels: 64)) { _ in shown.files.append(first) }
        #expect(kept?.width == 64 && shown.files == [second])
    }

    @MainActor @Test func aFewAreKeptAndNoneOnceCleared() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let images = ImagePreviewImages()
        let files = try (0..<6).map { try Self.png(40 + $0, 30, in: folder) }
        for file in files {
            let done = Handed()
            _ = images.image(ImagePreviewImages.Key(file: file, pixels: 64)) { _ in done.files.append(file) }
            try await Self.wait { !done.files.isEmpty }
        }
        #expect(images.keys.map(\.file) == Array(files.suffix(ImagePreviewImages.kept)), "the last \(ImagePreviewImages.kept) used")

        let gate = DispatchSemaphore(value: 0)
        images.decode = { key in
            gate.wait()
            return ImagePreviewImages.thumbnail(key)
        }
        let late = Handed()
        let lateFile = try Self.png(50, 50, in: folder)
        _ = images.image(ImagePreviewImages.Key(file: lateFile, pixels: 64)) { _ in late.files.append(lateFile) }
        images.clear()
        #expect(images.keys.isEmpty)
        gate.signal()
        try await Task.sleep(for: .milliseconds(100))
        #expect(late.files.isEmpty && images.keys.isEmpty, "a result from before the clear dropped")
    }

    @Test func aRowsThumbnailFindsItsKeptImage() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = ClipboardHistoryStore.loaded(url: folder.appendingPathComponent("clipboard-history.json"))
        let png = try Data(contentsOf: try Self.png(400, 200, in: folder, name: "copied"))
        store.record("a text", at: Date(timeIntervalSince1970: 1_800_000_000), limit: 20)
        #expect(store.recordImage(ClipboardImage(data: png, width: 400, height: 200), at: Date(timeIntervalSince1970: 1_800_000_100), limit: 20))
        let thumbnail = try #require(store.items.first?.image?.thumbnail)
        let found = try #require(store.image(thumbnail: thumbnail))
        #expect(found.image.width == 400 && found.image.height == 200)
        #expect(try Data(contentsOf: found.file) == png, "its PNG, not the thumbnail")
        #expect(store.image(thumbnail: folder.appendingPathComponent("elsewhere.png").path) == nil, "another file (a command's icon): none")
        store.clear()
        #expect(store.image(thumbnail: thumbnail) == nil, "no longer kept: none")
    }
}

@MainActor private final class Handed {
    var images: [CGImage] = []
    var files: [URL] = []
}

private final class Threads: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Bool] = []
    var onMain: [Bool] { lock.withLock { values } }
    func add(_ main: Bool) { lock.withLock { values.append(main) } }
}
