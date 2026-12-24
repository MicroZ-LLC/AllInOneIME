import AllInOneIMEMac
import AppKit
import ApplicationServices
import os

enum TerminalPaste {
    private static let posted = OSAllocatedUnfairLock(initialState: PostedKeys())

    @MainActor
    static func isAllowed() -> Bool {
        guard ClipboardSnapshot.canTake(.general, access: SystemClipboard().access) else { return false }
        if AXIsProcessTrusted() { return true }
        if !asked {
            asked = true
            let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        }
        return false
    }

    @MainActor private static var asked = false

    @MainActor
    static func isOurs(_ event: NSEvent) -> Bool {
        let marked = event.cgEvent.map(PostedKeys.isMarked) ?? false
        let key = PostedKeys.Key(event)
        return posted.withLock { $0.handedOver(key, marked: marked, now: ProcessInfo.processInfo.systemUptime) }
    }

    static func passesTap(_ type: CGEventType, _ event: CGEvent) -> Bool {
        guard PostedKeys.isMarked(event) else { return false }
        if type == .keyDown {
            let key = PostedKeys.Key(keyCode: UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode)),
                                     modifiers: event.flags.rawValue, timestamp: TimeInterval(event.timestamp) / 1_000_000_000)
            _ = posted.withLock { $0.atTap(key, marked: true, now: ProcessInfo.processInfo.systemUptime) }
        }
        return true
    }

    @MainActor
    static func postControlV() { postVWhenUp(.maskControl) }

    @MainActor
    static func postCommandV() { postVWhenUp(.maskCommand) }

    @MainActor
    private static func postVWhenUp(_ flags: CGEventFlags) {
        Task { @MainActor in
            await modifiersUp()
            postV(flags)
        }
    }

    @MainActor @discardableResult
    static func modifiersUp() async -> Bool {
        let held: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]
        var waited = false
        for _ in 0..<50 where !CGEventSource.flagsState(.hidSystemState).intersection(held).isEmpty {
            waited = true
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return waited
    }

    @MainActor
    static var frontmost: pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }

    static let switchSettle: TimeInterval = 0.2

    @MainActor
    private static func stillFront(_ app: pid_t?) async -> Bool {
        if await modifiersUp() { try? await Task.sleep(nanoseconds: UInt64(switchSettle * 1_000_000_000)) }
        return frontmost == app
    }

    @MainActor
    private static func postV(_ flags: CGEventFlags) { post(0x09, flags, tap: .cghidEventTap) }

    @MainActor
    static func post(_ keyCode: CGKeyCode, _ flags: CGEventFlags = [], times: Int = 1,
                     tap: CGEventTapLocation = .cgSessionEventTap) {
        let source = CGEventSource(stateID: .privateState)
        for _ in 0..<max(times, 0) {
            posted.withLock { $0.posting(keyCode: keyCode, modifiers: flags.rawValue, now: ProcessInfo.processInfo.systemUptime) }
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: down)
                event?.flags = flags
                event?.setIntegerValueField(.eventSourceUserData, value: PostedKeys.marker)
                event?.post(tap: tap)
            }
        }
    }

    @MainActor static var lookBeforeWrite: (@MainActor () -> Void)?
    @MainActor static var didPutBack: (@MainActor (_ count: Int, _ was: Int) -> Void)?

    @MainActor private static var pending: (ours: Int, before: ClipboardSnapshot, was: Int)?

    static let keepTimeout: TimeInterval = 0.25

    @MainActor
    private static func userClipboard(_ pasteboard: NSPasteboard) async -> (snapshot: ClipboardSnapshot, was: Int)? {
        if let pending, pending.ours == pasteboard.changeCount { return (pending.before, pending.was) }
        let was = pasteboard.changeCount
        let snapshot = await ClipboardSnapshot.take(pasteboard, access: SystemClipboard().access, within: keepTimeout)
        if let pending, pending.ours == pasteboard.changeCount { return (pending.before, pending.was) }
        return snapshot.map { ($0, was) }
    }

    @MainActor
    private static func putBack(after ours: Int, to pasteboard: NSPasteboard) {
        guard let pending, pending.ours == ours else { return }
        self.pending = nil
        guard pasteboard.changeCount == ours else { return }
        pending.before.restore(to: pasteboard)
        didPutBack?(pasteboard.changeCount, pending.was)
    }

    private final class TextProvider: NSObject, NSPasteboardItemDataProvider {
        let text: String
        private(set) var read = false

        init(text: String) { self.text = text }

        func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
            if type == .string { item.setString(text, forType: .string) }
            read = true
        }
    }

    static let textReadTimeout: TimeInterval = 5, textPutBackAfterRead: TimeInterval = 0.5

    @MainActor @discardableResult
    static func paste(_ text: String) async -> Bool? {
        let provider = TextProvider(text: text)
        let ours: Int
        switch await write(provider, for: [.string], thenPost: .maskCommand, into: frontmost) {
        case .posted(let count): ours = count
        case .notKept: return false
        case .stopped: return nil
        }
        let steps = Int(textReadTimeout / 0.02)
        await Task { @MainActor in
            for _ in 0..<steps where !provider.read && pending?.ours == ours { try? await Task.sleep(nanoseconds: 20_000_000) }
        }.value
        Task { @MainActor in
            if provider.read { try? await Task.sleep(nanoseconds: UInt64(textPutBackAfterRead * 1_000_000_000)) }
            putBack(after: ours, to: NSPasteboard.general)
        }
        return true
    }

    private enum Written {
        case posted(Int), notKept, stopped
    }

    @MainActor
    private static func write(_ provider: any NSPasteboardItemDataProvider, for types: [NSPasteboard.PasteboardType],
                              thenPost flags: CGEventFlags, into app: pid_t?) async -> Written {
        let pasteboard = NSPasteboard.general
        lookBeforeWrite?()
        let kept = await userClipboard(pasteboard)
        guard !Task.isCancelled, frontmost == app else { return .stopped }
        guard let before = kept else { return .notKept }
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setDataProvider(provider, forTypes: types)
        item.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        pasteboard.writeObjects([item])
        let ours = pasteboard.changeCount
        pending = (ours, before.snapshot, before.was)
        guard await stillFront(app), !Task.isCancelled else {
            putBack(after: ours, to: pasteboard)
            return .stopped
        }
        postV(flags)
        return .posted(ours)
    }

    private final class ImageProvider: NSObject, NSPasteboardItemDataProvider {
        let png: Data
        private(set) var read = false

        init(png: Data) { self.png = png }

        func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
            if type == .png {
                item.setData(png, forType: .png)
            } else if type == .tiff, let tiff = NSImage(data: png)?.tiffRepresentation {
                item.setData(tiff, forType: .tiff)
            }
            read = true
        }
    }

    @MainActor private static var providing: ImageProvider?

    @MainActor
    static func pasteImage(_ png: Data, controlV: Bool) async { await pasteImage(png, controlV: controlV, into: frontmost) }

    @MainActor
    static func pasteImage(_ png: Data, controlV: Bool, into app: pid_t?) async {
        let flags: CGEventFlags = controlV ? .maskControl : .maskCommand
        let provider = ImageProvider(png: png)
        providing = provider
        let written = await write(provider, for: [.png, .tiff], thenPost: flags, into: app)
        guard case .posted(let ours) = written else {
            providing = nil
            guard case .notKept = written else { return }
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setData(png, forType: .png)
            if await stillFront(app) { postV(flags) }
            return
        }
        for _ in 0..<60 where !provider.read { try? await Task.sleep(nanoseconds: 50_000_000) }
        if provider.read { try? await Task.sleep(nanoseconds: 1_500_000_000) }
        if providing === provider { providing = nil }
        putBack(after: ours, to: NSPasteboard.general)
    }
}
