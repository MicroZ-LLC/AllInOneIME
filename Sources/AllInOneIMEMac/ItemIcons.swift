import AllInOneIMECore
import AppKit
import Foundation

public final class ItemIcons: @unchecked Sendable {
    public static let shared = ItemIcons()

    public static let size: CGFloat = 20
    static let scale: CGFloat = 2

    public let limit: Int
    private let loader: @Sendable (String) -> NSImage?
    private let tells: DispatchQueue
    private let queue = DispatchQueue(label: "com.allinoneime.inputmethod.item-icons", qos: .userInitiated)
    private let ahead = DispatchQueue(label: "com.allinoneime.inputmethod.item-icons.ahead", qos: .utility)
    private let lock = NSLock()
    private var kept: [String: (image: NSImage?, used: UInt64)] = [:]
    private var clock: UInt64 = 0
    private var asked: Set<String> = []
    private var loaded: (@Sendable (Set<String>) -> Void)?

    public var onLoaded: (@Sendable (Set<String>) -> Void)? {
        get { lock.withLock { loaded } }
        set { lock.withLock { loaded = newValue } }
    }

    public init(
        limit: Int = 512, loader: @escaping @Sendable (String) -> NSImage? = { ItemIcons.finderIcon($0) },
        tells: DispatchQueue = .main
    ) {
        self.limit = max(limit, 1)
        self.loader = loader
        self.tells = tells
    }

    public func icon(_ path: String) -> NSImage? {
        lock.withLock { use(path)?.image }
    }

    public func icon(requesting path: String) -> NSImage? {
        let (image, ask) = lock.withLock { () -> (NSImage?, Bool) in
            if let entry = use(path) { return (entry.image, false) }
            return (nil, asked.insert(path).inserted)
        }
        guard ask else { return image }
        queue.async { [self] in
            if lock.withLock({ kept[path] == nil }) { keep(path, loader(path)) }
            let told = lock.withLock { () -> (@Sendable (Set<String>) -> Void)? in
                asked.remove(path)
                return loaded
            }
            if let told { tells.async { told([path]) } }
        }
        return nil
    }

    public func prefetch(_ paths: [String]) {
        let wanted = Array(paths.prefix(limit / 2))
        guard !wanted.isEmpty else { return }
        ahead.async { [self] in preload(wanted) }
    }

    public func load(_ paths: [String]) async {
        guard lock.withLock({ paths.contains { kept[$0] == nil } }) else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            DispatchQueue.global(qos: .userInitiated).async { [self] in
                preload(paths)
                continuation.resume()
            }
        }
    }

    public func preload(_ paths: [String]) {
        assert(!Thread.isMainThread, "item icons are read off the main thread")
        for path in paths where lock.withLock({ kept[path] == nil }) {
            keep(path, loader(path))
        }
    }

    private func use(_ path: String) -> (image: NSImage?, used: UInt64)? {
        guard kept[path] != nil else { return nil }
        clock += 1
        kept[path]?.used = clock
        return kept[path]
    }

    private func keep(_ path: String, _ image: NSImage?) {
        lock.withLock {
            clock += 1
            kept[path] = (image, clock)
            guard kept.count > limit else { return }
            for (old, _) in kept.sorted(by: { $0.value.used < $1.value.used }).prefix(kept.count - limit) { kept[old] = nil }
        }
    }

    public static func finderIcon(_ path: String, size: CGFloat = size) -> NSImage? {
        guard Mounts().isLocal(path), FileManager.default.fileExists(atPath: path) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: path)
        let pixels = Int((size * CGFloat(RowMagnification.peak) * scale).rounded(.up))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        icon.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage().map { NSImage(cgImage: $0, size: NSSize(width: size, height: size)) }
    }
}
