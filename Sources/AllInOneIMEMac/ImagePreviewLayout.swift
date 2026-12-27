import AllInOneIMECore
import CoreGraphics
import Foundation
import ImageIO

public enum ImagePreviewLayout {
    public static let maxSide: CGFloat = 360
    public static let minSide: CGFloat = 160
    public static let gap: CGFloat = 8

    public struct Panel: Equatable, Sendable {
        public var frame: CGRect
        public var hovered: Int?
        public var chosen: Int?
        public var visible: CGRect
        public var scale: CGFloat
        public var kept: BesideLayout.Kept?

        public init(frame: CGRect, hovered: Int?, chosen: Int?, visible: CGRect, scale: CGFloat, kept: BesideLayout.Kept? = nil) {
            (self.frame, self.hovered, self.chosen, self.visible, self.scale) = (frame, hovered, chosen, visible, scale)
            self.kept = kept
        }
    }

    public struct ImageRow: Equatable, Sendable {
        public var pixels: CGSize
        public var top: CGFloat

        public init(pixels: CGSize, top: CGFloat) {
            (self.pixels, self.top) = (pixels, top)
        }
    }

    public struct Shown: Equatable, Sendable {
        public var row: Int
        public var imageSize: CGSize
        public var frame: CGRect

        public init(row: Int, imageSize: CGSize, frame: CGRect) {
            (self.row, self.imageSize, self.frame) = (row, imageSize, frame)
        }
    }

    public static func shown(_ panel: Panel?, inset: CGFloat = 0, image: (Int) -> ImageRow?) -> Shown? {
        guard let panel, let index = row(hovered: panel.hovered, chosen: panel.chosen, isImage: { image($0) != nil }),
              let row = image(index) else { return nil }
        let size = Self.size(pixels: row.pixels, scale: panel.scale)
        let placed = panel.kept.map { BesideLayout.image(size, inset: inset, list: panel.frame, beside: $0, visible: panel.visible) }
            ?? frame(image: size, inset: inset, panel: panel.frame, rowTop: row.top, visible: panel.visible)
        return placed.map { Shown(row: index, imageSize: $0.image, frame: $0.frame) }
    }

    public static func row(hovered: Int?, chosen: Int?, isImage: (Int) -> Bool) -> Int? {
        if let hovered, isImage(hovered) { return hovered }
        if let chosen, isImage(chosen) { return chosen }
        return nil
    }

    public static func size(pixels: CGSize, scale: CGFloat) -> CGSize {
        guard pixels.width > 0, pixels.height > 0 else { return .zero }
        let scale = max(scale, 1)
        let points = CGSize(width: pixels.width / scale, height: pixels.height / scale)
        let factor = min(1, maxSide / max(points.width, points.height))
        return CGSize(width: max((points.width * factor).rounded(), 1), height: max((points.height * factor).rounded(), 1))
    }

    public static func frame(image size: CGSize, inset: CGFloat = 0, panel: CGRect, rowTop: CGFloat,
                             visible: CGRect) -> (image: CGSize, frame: CGRect)? {
        guard size.width > 0, size.height > 0, size.height + 2 * inset <= visible.height else { return nil }
        let right = panel.maxX + gap, left = panel.minX - gap
        let x: CGFloat, image: CGSize
        if right >= visible.minX, let fitted = fitted(size, width: visible.maxX - right - 2 * inset) {
            (x, image) = (right, fitted)
        } else if left <= visible.maxX, let fitted = fitted(size, width: left - visible.minX - 2 * inset) {
            (x, image) = (left - fitted.width - 2 * inset, fitted)
        } else {
            return nil
        }
        let outer = CGSize(width: image.width + 2 * inset, height: image.height + 2 * inset)
        let y = min(max(rowTop - outer.height, visible.minY), visible.maxY - outer.height)
        return (image, CGRect(x: x, y: y, width: outer.width, height: outer.height))
    }

    static func fitted(_ size: CGSize, width: CGFloat) -> CGSize? {
        if size.width <= width { return size }
        let narrowed = width.rounded(.down)
        guard narrowed > 0 else { return nil }
        let fitted = CGSize(width: narrowed, height: max((size.height * narrowed / size.width).rounded(), 1))
        return max(fitted.width, fitted.height) >= minSide ? fitted : nil
    }
}

@MainActor
public final class ImagePreviewImages {
    public struct Key: Hashable, Sendable {
        public var file: URL
        public var pixels: Int

        public init(file: URL, pixels: Int) {
            (self.file, self.pixels) = (file, pixels)
        }
    }

    public static let kept = 4

    public var decode: @Sendable (Key) -> CGImage? = { ImagePreviewImages.thumbnail($0) }
    private let queue = DispatchQueue(label: "com.allinoneime.inputmethod.image-preview", qos: .userInitiated)
    private var cache: [(key: Key, image: CGImage)] = []
    private var wanted: (key: Key, done: @MainActor (CGImage) -> Void)?
    private let current = WantedKey()
    private var underway: Set<Key> = []
    private var generation = 0

    public init() {}

    public var keys: [Key] { cache.map(\.key) }

    public func image(_ key: Key, done: @escaping @MainActor (CGImage) -> Void) -> CGImage? {
        current.key = key
        if let index = cache.firstIndex(where: { $0.key == key }) {
            let hit = cache.remove(at: index)
            cache.append(hit)
            wanted = nil
            return hit.image
        }
        wanted = (key, done)
        if !underway.contains(key) { ask(key) }
        return nil
    }

    public func clear() {
        generation += 1
        current.key = nil
        wanted = nil
        underway = []
        cache = []
    }

    private func ask(_ key: Key) {
        underway.insert(key)
        let (decode, current, generation) = (decode, current, generation)
        queue.async { [weak self] in
            let skipped = current.key != key
            let decoded = Decoded(image: skipped ? nil : decode(key))
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.came(decoded.image, for: key, skipped: skipped, generation: generation) }
            }
        }
    }

    private func came(_ image: CGImage?, for key: Key, skipped: Bool, generation: Int) {
        guard generation == self.generation else { return }
        underway.remove(key)
        if skipped, wanted?.key == key { return ask(key) }
        guard let image else {
            if !skipped, wanted?.key == key {
                CoreLog(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")
                    .notice("image preview: the image couldn't be decoded at \(key.pixels) px; the row's thumbnail stays")
            }
            return
        }
        cache.removeAll { $0.key == key }
        cache.append((key, image))
        if cache.count > Self.kept { cache.removeFirst(cache.count - Self.kept) }
        guard let wanted, wanted.key == key else { return }
        self.wanted = nil
        wanted.done(image)
    }

    public nonisolated static func thumbnail(_ key: Key) -> CGImage? {
        guard key.pixels > 0,
              let source = CGImageSourceCreateWithURL(key.file as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: key.pixels, kCGImageSourceShouldCacheImmediately: true]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

private final class WantedKey: @unchecked Sendable {
    private let lock = NSLock()
    private var value: ImagePreviewImages.Key?
    var key: ImagePreviewImages.Key? {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}

private struct Decoded: @unchecked Sendable {
    let image: CGImage?
}
