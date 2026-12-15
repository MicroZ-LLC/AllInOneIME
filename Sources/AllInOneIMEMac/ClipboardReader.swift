import AllInOneIMECore
import AppKit
import UniformTypeIdentifiers

/// Where the clipboard is read off the main thread: clipboard history's look at a copy, ⌃V's read, the snapshot a paste
/// of ours keeps to put back (`ClipboardSnapshot`). An app may hand its data over only when it is read and be slow to
/// (Excel, a remote desktop, an image of hundreds of MB): read on the main thread, typing in every app waited for it.
///
/// One read at a time, on one serial queue, each through a connection of its own to the pasteboard
/// (`PasteboardConnection`), never AppKit's `NSPasteboard` object, which the main thread goes on using: that object is
/// one for every thread, and read from another while the main thread used it, it crashed (SIGSEGV in
/// `-[NSPasteboard _updateTypeCacheIfNeeded]`, reproduced in a minute of reads beside the main thread's). Two reads at
/// once through the Pasteboard Manager crashed too (in the table of translations HIServices makes on first use). One
/// exception: a read still running at its limit (an app that doesn't hand its data over: a frozen one, which macOS gives
/// up on only after a minute) would hold every read after it for as long; those go on a new queue (`queue`), beside it.
/// That is safe: the hung read is past its first use, waiting for the app (checked on a Mac: tens of thousands of reads
/// beside one that hung for a minute, through its end, all came back, none failed).
public enum ClipboardReader {
    /// The queue reads go on now: a new one once a read on it is still running at its limit.
    static var queue: DispatchQueue { current.withLock { $0 } }
    private static let current = Locked(initialState: newQueue())
    private static func newQueue() -> DispatchQueue {
        DispatchQueue(label: "com.allinoneime.inputmethod.clipboard-reads", qos: .userInitiated)
    }

    /// `body` run on the reader's queue (after the reads before it), never on the calling thread: what it returned, or
    /// nil where it isn't done within `limit` (it runs on: a read can't be stopped; the reads after it go on a new queue,
    /// `queue`, and what it returns is dropped).
    public static func read<T: Sendable>(within limit: TimeInterval, _ body: @escaping @Sendable () -> T) async -> T? {
        await withCheckedContinuation { continuation in
            let answer = Answer(continuation)
            read(within: limit, body) { answer.give($0) }
        }
    }

    /// `body` run on the reader's queue, and `done` told once, from another thread: with what it returned, or nil at
    /// `limit` if it isn't done by then. Not run at all where `limit` passed before its turn (a read before it still
    /// running): its caller has had its nil, and nobody waits for what it would read.
    public static func read<T: Sendable>(within limit: TimeInterval, _ body: @escaping @Sendable () -> T,
                                         then done: @escaping @Sendable (T?) -> Void) {
        let once = Once(done)
        run(once, body, on: queue)
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + limit) {
            guard once.give(nil), let ranOn = once.ranOn else { return }
            // Still running: the reads after it go on a new queue, not behind it.
            fieldLog.notice("clipboard: a read isn't done in time; the reads after it go beside it")
            current.withLock { if $0 === ranOn { $0 = newQueue() } }
        }
    }

    /// `body` run on `queue`, unless a hung read made a new queue the one in use since (`queue`): then on that one. A
    /// read queued behind the hung one, its turn come once that one ended, never runs beside a read on the new queue.
    private static func run<T: Sendable>(_ once: Once<T>, _ body: @escaping @Sendable () -> T, on queue: DispatchQueue) {
        queue.async {
            let now = Self.queue
            guard now === queue else { return run(once, body, on: now) }
            guard once.start(on: queue) else { return }
            once.give(body())
        }
    }

    /// A callback called once, whichever of its callers comes first.
    private final class Once<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var done: (@Sendable (T?) -> Void)?
        private var started = false
        private var queue: DispatchQueue?

        init(_ done: @escaping @Sendable (T?) -> Void) { self.done = done }

        /// The queue its read runs on, once started.
        var ranOn: DispatchQueue? { lock.withLock { queue } }

        /// Its read starting on `queue`: false, not to be run, where it has been told already (its time was up before
        /// its turn).
        func start(on queue: DispatchQueue) -> Bool {
            lock.withLock {
                started = done != nil
                if started { self.queue = queue }
                return started
            }
        }

        /// Told `value`, unless it has been already; whether its read was running then (started and not done: told at
        /// its limit, it is still running).
        @discardableResult
        func give(_ value: T?) -> Bool {
            let (waiting, running) = lock.withLock {
                defer { done = nil }
                return (done, started && done != nil)
            }
            waiting?(value)
            return running
        }
    }

    /// A continuation resumed once.
    private final class Answer<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T?, Never>?

        init(_ continuation: CheckedContinuation<T?, Never>) { self.continuation = continuation }

        func give(_ value: T?) {
            let waiting = lock.withLock {
                defer { continuation = nil }
                return continuation
            }
            waiting?.resume(returning: value)
        }
    }
}

/// A pasteboard as read through Carbon's Pasteboard Manager: a connection of its own to it, synchronized as it is made,
/// so it reads it as it is now (`ClipboardReader`: never `NSPasteboard`'s object off the main thread). Made and used on
/// the reader's queue, one read.
struct PasteboardConnection {
    /// An item's id on the pasteboard and its types: those it was written with, in their order, without those the system
    /// makes from them (a PNG's TIFF, JPEG and the rest): what `NSPasteboardItem.types` has. `offered`: with those too, as
    /// `NSPasteboard.types` lists them.
    struct Item {
        let id: PasteboardItemID
        let types: [String]
        let offered: [String]
    }

    private let pasteboard: Pasteboard
    let items: [Item]
    /// Whether every item and every item's types could be listed: not where the pasteboard's count, an item's id or its
    /// types couldn't be had (those items left out, or listed without types).
    let complete: Bool
    /// What the system keeps beside UTF-8 text, made from it.
    static let besideText: Set<String> = ["com.apple.traditional-mac-plain-text", "public.utf16-plain-text"]

    /// The pasteboard named `name` (the general one: `NSPasteboard.Name.general`, the clipboard); nil where it can't be
    /// opened.
    init?(_ name: NSPasteboard.Name) {
        var opened: Pasteboard?
        guard PasteboardCreate(name.rawValue as CFString, &opened) == noErr, let pasteboard = opened else { return nil }
        PasteboardSynchronize(pasteboard)
        self.pasteboard = pasteboard
        var count = 0
        guard PasteboardGetItemCount(pasteboard, &count) == noErr else {
            (items, complete) = ([], false)
            return
        }
        var complete = true
        items = (0..<count).compactMap { index -> Item? in
            var found: PasteboardItemID?
            guard PasteboardGetItemIdentifier(pasteboard, index + 1, &found) == noErr, let id = found else {
                complete = false
                return nil
            }
            var listed: CFArray?
            guard PasteboardCopyItemFlavors(pasteboard, id, &listed) == noErr else {
                complete = false
                return Item(id: id, types: [], offered: [])
            }
            let offered = (listed as? [String]) ?? []
            let types = offered.filter { type in
                var flags = PasteboardFlavorFlags()
                return PasteboardGetItemFlavorFlags(pasteboard, id, type as CFString, &flags) != noErr
                    || !flags.contains(.systemTranslated)
            }
            // Beside UTF-8 text the system keeps the old Mac's and UTF-16's of it too, unflagged; NSPasteboardItem lists
            // neither (a snapshot put back as it lists them, they're made again).
            let own = types.contains("public.utf8-plain-text") ? types.filter { !Self.besideText.contains($0) } : types
            return Item(id: id, types: own, offered: offered)
        }
        self.complete = complete
    }

    /// Every item's types, in order (the first item's first: what `NSPasteboard.types` begins with).
    var types: [String] { items.flatMap(\.types) }
    /// With those the system makes from them, as `NSPasteboard.types` has them.
    var offered: [String] { items.flatMap(\.offered) }

    /// `types` with an old name the system made a dynamic type for (`dyn.…`) by that name too, as `NSPasteboard.types`
    /// gives it ("Pasteboard generator type"): among the markers clipboard history and ⌃V leave alone.
    static func named(_ types: [String]) -> [String] {
        types + types.compactMap { type in
            type.hasPrefix("dyn.") ? UTType(type)?.tags[UTTagClass(rawValue: "com.apple.nspboard-type")]?.first : nil
        }
    }

    /// `item`'s data of `type` (one the system makes from its own types too); nil where it has none. An app's data handed
    /// over only when read comes now: this waits for it.
    func data(_ item: Item, _ type: String) -> Data? {
        var data: CFData?
        guard PasteboardCopyItemFlavorData(pasteboard, item.id, type as CFString, &data) == noErr else { return nil }
        return data as Data?
    }

    /// The first item's with `type`'s data (as `NSPasteboard.data(forType:)` reads it), one the system makes too.
    func data(_ type: String) -> Data? {
        for item in items where item.offered.contains(type) {
            if let data = data(item, type) { return data }
        }
        return nil
    }

    /// Its plain text, as `NSPasteboard.string(forType: .string)` reads it (UTF-8, or UTF-16 where an app wrote only that),
    /// else rich text's (RTF, read as plain text): the first item that has one; nil: no text.
    func text() -> String? {
        for item in items {
            if item.types.contains("public.utf8-plain-text"), let data = data(item, "public.utf8-plain-text") {
                return String(decoding: data, as: UTF8.self)
            }
            for type in ["public.utf16-plain-text", "public.utf16-external-plain-text"] where item.types.contains(type) {
                if let data = data(item, type), let text = String(data: data, encoding: type == "public.utf16-plain-text" ? .utf16LittleEndian : .utf16) {
                    return text
                }
            }
            if item.types.contains("public.rtf"), let rtf = data(item, "public.rtf") {
                return NSAttributedString(rtf: rtf, documentAttributes: nil)?.string
            }
        }
        return nil
    }
}
