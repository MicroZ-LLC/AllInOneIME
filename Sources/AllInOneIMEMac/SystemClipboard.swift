import AppKit
import Foundation
import ImageIO

public struct ClipboardImage: Equatable, Sendable {
    public var data: Data
    public var width: Int
    public var height: Int

    public init(data: Data, width: Int, height: Int) {
        (self.data, self.width, self.height) = (data, width, height)
    }

    public static let types: Set<String> = ["public.png", "public.tiff", "public.jpeg", "public.heic", "com.compuserve.gif"]
    public static let maxPixels = 40_000_000
    public static let maxDataBytes = 60 * 1024 * 1024

    public static func from(_ data: Data) -> ClipboardImage? {
        guard data.count <= maxDataBytes, let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width * height <= maxPixels
        else { return nil }
        return ClipboardImage(data: data, width: width, height: height)
    }

    func pngData() -> Data? {
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return data }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }
}

public final class SystemClipboard: ClipboardSource, @unchecked Sendable {
    public let name: NSPasteboard.Name

    public init(name: NSPasteboard.Name? = nil) { self.name = name ?? NSPasteboard.general.name }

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

    public static let remoteType = "com.apple.is-remote-clipboard"

    public func image() -> ClipboardImage? {
        guard let connection = PasteboardConnection(name), let first = connection.types.first, ClipboardImage.types.contains(first),
              !connection.types.contains(Self.remoteType), let data = connection.data(first)
        else { return nil }
        return ClipboardImage.from(data)
    }

    static let hidden: Set<String> = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "com.agilebits.onepassword",
                                      "de.petermaurer.TransientPasteboardType", "com.typeit4me.clipping", "Pasteboard generator type",
                                      "net.antelle.keeweb"]

    public func content(imageData: Bool = true) -> ClipboardContent {
        guard let connection = PasteboardConnection(name) else { return .none }
        let types = PasteboardConnection.named(connection.offered)
        guard Self.hidden.isDisjoint(with: types) else { return .none }
        if let text = connection.text() { return .text(text) }
        for type in ["public.png", "public.tiff"] where types.contains(type) {
            guard imageData else { return .image(Data()) }
            if let image = connection.data(type) { return .image(image) }
        }
        return .none
    }
}
