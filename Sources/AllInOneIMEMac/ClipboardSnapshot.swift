import AppKit

public struct ClipboardSnapshot: Sendable {
    public let items: [[(type: NSPasteboard.PasteboardType, data: Data)]]

    public init(items: [[(type: NSPasteboard.PasteboardType, data: Data)]]) { self.items = items }

    public static func canTake(_ pasteboard: NSPasteboard, access: ClipboardAccess) -> Bool {
        let remote = NSPasteboard.PasteboardType(SystemClipboard.remoteType)
        return access == .allowed && !(pasteboard.pasteboardItems ?? []).contains { $0.types.contains(remote) }
    }

    public static func take(_ pasteboard: NSPasteboard, access: ClipboardAccess) -> ClipboardSnapshot? {
        guard canTake(pasteboard, access: access) else { return nil }
        return ClipboardSnapshot(
            items: (pasteboard.pasteboardItems ?? []).map { item in
                item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
            })
    }

    @MainActor
    public static func take(_ pasteboard: NSPasteboard, access: ClipboardAccess, within limit: TimeInterval) async -> ClipboardSnapshot? {
        guard canTake(pasteboard, access: access) else { return nil }
        let (was, name) = (pasteboard.changeCount, pasteboard.name)
        let snapshot = await ClipboardReader.read(within: limit) { read(name) }
        return pasteboard.changeCount == was ? snapshot ?? nil : nil
    }

    static func read(_ name: NSPasteboard.Name) -> ClipboardSnapshot? {
        guard let connection = PasteboardConnection(name), connection.complete else { return nil }
        var items: [[(type: NSPasteboard.PasteboardType, data: Data)]] = []
        for item in connection.items {
            var kept: [(type: NSPasteboard.PasteboardType, data: Data)] = []
            for type in item.types {
                guard let data = connection.data(item, type) else {
                    fieldLog.notice("clipboard: not kept to put back after our paste, a type of it can't be read")
                    return nil
                }
                kept.append((NSPasteboard.PasteboardType(type), data))
            }
            items.append(kept)
        }
        return ClipboardSnapshot(items: items)
    }

    public func restore(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        guard !items.isEmpty else { return }
        pasteboard.writeObjects(
            items.map { types in
                let item = NSPasteboardItem()
                for (type, data) in types { item.setData(data, forType: type) }
                return item
            })
    }
}
