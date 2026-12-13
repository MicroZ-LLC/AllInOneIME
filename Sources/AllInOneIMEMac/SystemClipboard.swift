import AppKit
import Foundation
import ImageIO

/// An image read off the clipboard as it was there (PNG, TIFF, JPEG…) and its size in pixels, told without decoding it
/// (`ClipboardImage.from`); its PNG and thumbnail are made off the main thread (`ClipboardHistoryStore.prepare`).
public struct ClipboardImage: Equatable, Sendable {
    public var data: Data
    public var width: Int
    public var height: Int

    public init(data: Data, width: Int, height: Int) {
        (self.data, self.width, self.height) = (data, width, height)
    }

    /// The image types a copy of an image puts first.
    public static let types: Set<String> = ["public.png", "public.tiff", "public.jpeg", "public.heic", "com.compuserve.gif"]
    /// The most pixels an image kept may have (a photo's 48 MP is past it: its PNG would be over the limit anyway), and the
    /// most bytes it may come as: larger ones are never decoded.
    public static let maxPixels = 40_000_000
    public static let maxDataBytes = 60 * 1024 * 1024

    /// `data` with its size in pixels, as the image's header tells it (nothing decoded); nil where it isn't an image, or
    /// it is too large to keep (`maxPixels`, `maxDataBytes`).
    public static func from(_ data: Data) -> ClipboardImage? {
        guard data.count <= maxDataBytes, let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width * height <= maxPixels
        else { return nil }
        return ClipboardImage(data: data, width: width, height: height)
    }

    /// As PNG (kept as it is when it is one).
    func pngData() -> Data? {
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return data }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}

/// The general pasteboard (or another one, by its name: a test's), as clipboard history and ⌃V read it. Its change count and
/// access are AppKit's, on the main thread; what was copied (`types`, `text`, `image`, `content`) is read through a
/// connection of its own (`PasteboardConnection`), never `NSPasteboard`'s object: on `ClipboardReader`'s queue, off the
/// main thread, which an app slow to hand its data over (Excel, a remote desktop) would hold up.
public final class SystemClipboard: ClipboardSource, @unchecked Sendable {
    // Unchecked: `name` is all it keeps, never changed.
    public let name: NSPasteboard.Name

    /// `name` nil: the general pasteboard's, as AppKit has it (asked on the main thread).
    public init(name: NSPasteboard.Name? = nil) { self.name = name ?? NSPasteboard.general.name }

    /// AppKit's object for it: the main thread's.
    private var pasteboard: NSPasteboard { NSPasteboard(name: name) }

    public var changeCount: Int { pasteboard.changeCount }

    public var access: ClipboardAccess {
        guard #available(macOS 15.4, *) else { return .allowed }
        switch pasteboard.accessBehavior {
        case .alwaysAllow: return .allowed
        case .alwaysDeny: return .denied
        case .default: return .notListed
        case .ask: return .asks
        @unknown default: return .asks
        }
    }

    public var types: [String] { PasteboardConnection(name).map { PasteboardConnection.named($0.types) } ?? [] }

    public func text() -> String? {
        guard let connection = PasteboardConnection(name), !connection.types.contains(Self.remoteType) else { return nil }
        return connection.text()
    }

    /// Universal Clipboard's marker: a copy made on an iPhone or another Mac, its data fetched from there when read (the
    /// main thread would wait on the network): never read for the history, its text nor its image.
    public static let remoteType = "com.apple.is-remote-clipboard"

    public func image() -> ClipboardImage? {
        guard let connection = PasteboardConnection(name), let first = connection.types.first, ClipboardImage.types.contains(first),
              !connection.types.contains(Self.remoteType), let data = connection.data(first)
        else { return nil }
        return ClipboardImage.from(data)
    }

    /// What a password manager or a clipboard tool marks as not to be read by others (nspasteboard.org's, and the older
    /// markers): ⌃V takes nothing of it.
    static let hidden: Set<String> = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "com.agilebits.onepassword",
                                      "de.petermaurer.TransientPasteboardType", "com.typeit4me.clipping", "Pasteboard generator type",
                                      "net.antelle.keeweb"]

    /// What ⌃V takes of it into a draft (`ClipboardContent`): its text first, else a PNG or TIFF image; nothing for what
    /// is marked as hidden (`hidden`). Without `imageData`, an image is told by its types alone, its data never read
    /// (`.image` with none: clipboard history's first row). Whether the user denied this app the clipboard is the
    /// caller's to check (`access`, on the main thread), and secure input.
    public func content(imageData: Bool = true) -> ClipboardContent {
        guard let connection = PasteboardConnection(name) else { return .none }
        // As NSPasteboard lists them: an image the system can give as a TIFF (a JPEG's) is one.
        let types = PasteboardConnection.named(connection.offered)
        guard Self.hidden.isDisjoint(with: types) else { return .none }
        if let text = connection.text() { return .text(text) }
        for type in ["public.png", "public.tiff"] where types.contains(type) {
            guard imageData else { return .image(Data()) }
            // Larger than a draft takes: the composer says so (`Composer.maxImageBytes`).
            if let image = connection.data(type) { return .image(image) }
        }
        return .none
    }
}
