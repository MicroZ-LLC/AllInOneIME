import AllInOneIMECore
import AppKit
import CryptoKit
import Foundation
import ImageIO

private final class LoadedList: @unchecked Sendable {
    private let lock = NSLock()
    private var value: [ClipboardHistoryItem]?
    var items: [ClipboardHistoryItem]? { lock.withLock { value } }
    func set(_ items: [ClipboardHistoryItem]) { lock.withLock { value = items } }
}

private final class PreparingIDs: @unchecked Sendable {
    private let lock = NSLock()
    private var counts: [String: Int] = [:]
    var ids: Set<String> { lock.withLock { Set(counts.keys) } }
    func insert(_ id: String) { lock.withLock { counts[id, default: 0] += 1 } }
    func remove(_ id: String) {
        lock.withLock {
            guard let count = counts[id] else { return }
            counts[id] = count > 1 ? count - 1 : nil
        }
    }
}

public final class ClipboardHistoryStore: @unchecked Sendable {
    public static var defaultURL: URL { CorePaths.dataDir.appendingPathComponent("clipboard-history.json") }
    static let thumbnailSide = 96

    public let url: URL
    public private(set) var generation = 0
    private static let writes = DispatchQueue(label: "com.allinoneime.inputmethod.clipboard-history", qos: .userInitiated)
    private var writes: DispatchQueue { Self.writes }
    private let preparing = PreparingIDs()
    private let folderLock = NSLock()
    public var imagesURL: URL {
        url.deletingLastPathComponent().appendingPathComponent(url.deletingPathExtension().lastPathComponent + "-images", isDirectory: true)
    }
    public var items: [ClipboardHistoryItem] {
        finishLoading()
        return current
    }
    private var current: [ClipboardHistoryItem] = []
    private let loaded = LoadedList()
    private var loadPending = true
    private var limitWhileLoading: Int?
    private var loadWaiters: [CheckedContinuation<Void, Never>] = []
    private var keptAsideIDs: Set<String> = []
    private var unarchived = false

    private struct File: Codable {
        struct Item: Codable {
            struct Image: Codable {
                var id: String
                var width: Int
                var height: Int
                var bytes: Int
            }

            var text: String
            var image: Image?
            var copiedAt: Date
        }

        var items: [Item]
    }

    private struct ReadFile: Decodable {
        struct Entry: Decodable {
            var item: File.Item?
            init(from decoder: Decoder) throws { item = try? File.Item(from: decoder) }
        }

        var items: [Entry]
    }

    private let moveFile: (URL, URL) throws -> Void
    private let readFile: @Sendable (URL) -> Data?

    public init(
        url: URL = ClipboardHistoryStore.defaultURL,
        moveFile: @escaping (URL, URL) throws -> Void = { try FileManager.default.moveItem(at: $0, to: $1) },
        readFile: @escaping @Sendable (URL) -> Data? = { try? Data(contentsOf: $0) }
    ) {
        self.url = url
        self.moveFile = moveFile
        self.readFile = readFile
        let onMain = Thread.isMainThread
        writes.async { [self] in
            load()
            if onMain { DispatchQueue.main.async { self.finishLoading() } }
        }
    }

    private func load() {
        let (read, clean) = read()
        let items: [ClipboardHistoryItem] = read.compactMap { item in
            guard let image = item.image else { return ClipboardHistoryItem(text: item.text, copiedAt: item.copiedAt) }
            guard FileManager.default.fileExists(atPath: imageURL(image.id).path) else { return nil }
            return ClipboardHistoryItem(
                image: kept(image.id, width: image.width, height: image.height, bytes: image.bytes),
                copiedAt: item.copiedAt)
        }
        unarchived = !clean
        if !clean, archive() { save(items) }
        keptAsideIDs = keptAside()
        loaded.set(items)
    }

    public var isLoading: Bool {
        finishLoading()
        return loadPending
    }

    @MainActor
    public func waitForLoad() async {
        while isLoading {
            await withCheckedContinuation { waiter in
                loadWaiters.append(waiter)
                writes.async { DispatchQueue.main.async { self.finishLoading() } }
            }
        }
    }

    private func finishLoading() {
        if loadPending, let read = loaded.items {
            loadPending = false
            let all = Self.merge(current, read, limit: nil)
            current = Self.merge(current, read, limit: limitWhileLoading)
            if current.count < all.count, let limit = limitWhileLoading { keep(limit) }
        }
        guard !loadPending, !loadWaiters.isEmpty else { return }
        let waiters = loadWaiters
        loadWaiters = []
        for waiter in waiters { waiter.resume() }
    }

    private static func merge(_ newer: [ClipboardHistoryItem], _ older: [ClipboardHistoryItem], limit: Int?) -> [ClipboardHistoryItem] {
        var out = newer
        for item in older where !out.contains(where: { same($0, item) }) { out.append(item) }
        return limit.map { Array(out.prefix(max($0, 1))) } ?? out
    }

    private static func same(_ a: ClipboardHistoryItem, _ b: ClipboardHistoryItem) -> Bool {
        if let one = a.image, let other = b.image { return one.id == other.id }
        return a.image == nil && b.image == nil && a.text == b.text
    }

    private func whole(_ items: [ClipboardHistoryItem], loading: Bool, limit: Int?) -> [ClipboardHistoryItem] {
        loading ? Self.merge(items, loaded.items ?? [], limit: limit) : items
    }

    private func read() -> (items: [File.Item], clean: Bool) {
        guard FileManager.default.fileExists(atPath: url.path) else { return ([], true) }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let file = readFile(url).flatMap { try? decoder.decode(ReadFile.self, from: $0) }
        let items = file?.items.compactMap(\.item) ?? []
        guard items.count != file?.items.count else { return (items, true) }
        CoreLog(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")
            .error("clipboard history: \(file.map { "\($0.items.count - items.count) items" } ?? "the file") unreadable")
        return (items, false)
    }

    private func archive() -> Bool {
        guard unarchived else { return true }
        let aside = url.deletingLastPathComponent()
            .appendingPathComponent("\(Self.asidePrefix(url))\(Int(Date().timeIntervalSince1970 * 1000)).json")
        do { try moveFile(url, aside) } catch {
            CoreLog(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")
                .error("clipboard history: could not move an unreadable file aside: \(String(describing: type(of: error)))")
            return false
        }
        unarchived = false
        keptAsideIDs = keptAside()
        return true
    }

    private static func asidePrefix(_ url: URL) -> String { url.deletingPathExtension().lastPathComponent + "-unreadable-" }

    private var asideURLs: [URL] {
        let folder = url.deletingLastPathComponent()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasPrefix(Self.asidePrefix(url)) }.map { folder.appendingPathComponent($0) }
    }

    private func keptAside() -> Set<String> {
        var ids: Set<String> = []
        for file in asideURLs {
            guard let data = try? Data(contentsOf: file), (try? JSONSerialization.jsonObject(with: data)) != nil else {
                return Set(Self.ids(in: imagesURL))
            }
            ids.formUnion(String(decoding: data, as: UTF8.self).matches(of: /[0-9a-f]{64}/).map { String($0.output) })
        }
        return ids
    }

    @discardableResult
    public func record(_ text: String, at date: Date, limit: Int, savingLater: Bool = true) -> Bool {
        finishLoading()
        guard current.first.map({ $0.image != nil || $0.text != text }) ?? true else { return false }
        current.removeAll { $0.image == nil && $0.text == text }
        current.insert(ClipboardHistoryItem(text: text, copiedAt: date), at: 0)
        keep(limit)
        return true
    }

    public func waitForWrites() {
        writes.sync {}
    }

    @discardableResult
    public static func drain(within seconds: TimeInterval) -> Bool {
        let done = DispatchSemaphore(value: 0)
        writes.async { done.signal() }
        return done.wait(timeout: .now() + seconds) == .success
    }

    public struct ReadyImage: Sendable {
        public var id: String
        public var width: Int
        public var height: Int
        public var bytes: Int
    }

    public enum Prepared: Sendable {
        case ready(ReadyImage)
        case tooLarge
        case notSaved
    }

    public func prepare(_ image: ClipboardImage) -> Prepared {
        guard let png = image.pngData(), png.count <= ClipboardHistoryImage.maxBytes else { return .tooLarge }
        let id = SHA256.hash(data: png).map { String(format: "%02x", $0) }.joined()
        let thumbnail = Self.thumbnail(png)
        folderLock.lock()
        defer { folderLock.unlock() }
        preparing.insert(id)
        do {
            try FileManager.default.createDirectory(
                at: imagesURL, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            excludeFromBackup(imagesURL)
            let file = imageURL(id)
            if !FileManager.default.fileExists(atPath: file.path) { try Platform.current.files.writePrivate(png, to: file) }
            if let thumbnail { try Platform.current.files.writePrivate(thumbnail, to: thumbnailURL(id)) }
        } catch {
            CoreLog(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")
                .error("clipboard history: could not save an image: \(String(describing: type(of: error)))")
            preparing.remove(id)
            return .notSaved
        }
        return .ready(ReadyImage(id: id, width: image.width, height: image.height, bytes: png.count))
    }

    @discardableResult
    public func add(_ image: ReadyImage, at date: Date, limit: Int) -> Bool {
        finishLoading()
        guard current.first?.image?.id != image.id else {
            preparing.remove(image.id)
            return false
        }
        current.removeAll { $0.image?.id == image.id }
        let kept = kept(image.id, width: image.width, height: image.height, bytes: image.bytes)
        let place = current.firstIndex { $0.copiedAt < date } ?? current.count
        current.insert(ClipboardHistoryItem(image: kept, copiedAt: date), at: place)
        keep(limit, releasing: image.id)
        return true
    }

    public func discard(_ image: ReadyImage) {
        preparing.remove(image.id)
        removeUnlisted()
    }

    @discardableResult
    public func recordImage(_ image: ClipboardImage, at date: Date, limit: Int) -> Bool {
        guard case let .ready(ready) = prepare(image) else { return false }
        return add(ready, at: date, limit: limit)
    }

    public func imageData(_ id: String) -> Data? {
        guard let file = imageFile(id) else { return nil }
        return try? Data(contentsOf: file)
    }

    public func imageFile(_ id: String) -> URL? {
        items.contains(where: { $0.image?.id == id }) ? imageURL(id) : nil
    }

    public func image(thumbnail path: String) -> (image: ClipboardHistoryImage, file: URL)? {
        guard let image = items.lazy.compactMap(\.image).first(where: { $0.thumbnail == path }) else { return nil }
        return (image, imageURL(image.id))
    }

    public func trim(to limit: Int) {
        if isLoading {
            limitWhileLoading = limit
            return
        }
        guard current.count > max(limit, 1) else { return }
        keep(limit)
    }

    public func clear() {
        generation += 1
        current = []
        loadPending = false
        finishLoading()
        writes.async { [self] in
            (keptAsideIDs, unarchived) = ([], false)
            for file in [url] + asideURLs { try? FileManager.default.removeItem(at: file) }
            removeUnlisted(listing: [])
        }
    }

    private func keep(_ limit: Int, releasing id: String? = nil) {
        current = Array(current.prefix(max(limit, 1)))
        let loading = isLoading
        if loading { limitWhileLoading = limit }
        guard !current.isEmpty || loading else {
            if let id { preparing.remove(id) }
            return clear()
        }
        let items = current
        writes.async { [self] in
            let whole = whole(items, loading: loading, limit: limit)
            save(whole)
            if let id { preparing.remove(id) }
            removeUnlisted(listing: whole)
        }
    }

    func imageURL(_ id: String) -> URL { imagesURL.appendingPathComponent("\(id).png") }
    func thumbnailURL(_ id: String) -> URL { imagesURL.appendingPathComponent("\(id)-thumb.png") }

    private func kept(_ id: String, width: Int, height: Int, bytes: Int) -> ClipboardHistoryImage {
        let thumbnail = thumbnailURL(id)
        return ClipboardHistoryImage(
            id: id, width: width, height: height, bytes: bytes,
            thumbnail: FileManager.default.fileExists(atPath: thumbnail.path) ? thumbnail.path : nil)
    }

    static func thumbnail(_ png: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(png as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: thumbnailSide,
        ]
        guard let small = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSBitmapImageRep(cgImage: small).representation(using: .png, properties: [:])
    }

    private func removeUnlisted() {
        let (items, loading, limit) = (current, isLoading, limitWhileLoading)
        writes.async { [self] in removeUnlisted(listing: whole(items, loading: loading, limit: limit)) }
    }

    private func removeUnlisted(listing items: [ClipboardHistoryItem]) {
        guard archive() else { return }
        folderLock.lock()
        defer { folderLock.unlock() }
        let listed = Set(items.compactMap { $0.image?.id }).union(preparing.ids).union(keptAsideIDs)
        for (name, id) in Self.files(in: imagesURL) where !listed.contains(id) {
            try? FileManager.default.removeItem(at: imagesURL.appendingPathComponent(name))
        }
        if listed.isEmpty { try? FileManager.default.removeItem(at: imagesURL) }
    }

    private static func files(in folder: URL) -> [(name: String, id: String)] {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { !$0.hasPrefix(".") }.map { name in
            (name, name.replacingOccurrences(of: "-thumb.png", with: "").replacingOccurrences(of: ".png", with: ""))
        }
    }

    private static func ids(in folder: URL) -> [String] { files(in: folder).map(\.id) }

    private func excludeFromBackup(_ url: URL) {
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }

    private func save(_ items: [ClipboardHistoryItem]) {
        guard archive() else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let file = File(
            items: items.map { item in
                File.Item(
                    text: item.text,
                    image: item.image.map { File.Item.Image(id: $0.id, width: $0.width, height: $0.height, bytes: $0.bytes) },
                    copiedAt: item.copiedAt)
            })
        guard let data = try? encoder.encode(file) else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Platform.current.files.writePrivate(data, to: url)
            excludeFromBackup(url)
        } catch {
            CoreLog(subsystem: "com.allinoneime.inputmethod.AllInOneIME", category: "ime")
                .error("clipboard history: could not save it: \(String(describing: type(of: error)))")
        }
    }
}
