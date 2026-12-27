import AllInOneIMECore
import AppKit
import UniformTypeIdentifiers

public enum ClipboardReader {
    static var queue: DispatchQueue { current.withLock { $0 } }
    private static let current = Locked(initialState: newQueue())
    private static func newQueue() -> DispatchQueue {
        DispatchQueue(label: "com.allinoneime.inputmethod.clipboard-reads", qos: .userInitiated)
    }

    public static func read<T: Sendable>(within limit: TimeInterval, _ body: @escaping @Sendable () -> T) async -> T? {
        await withCheckedContinuation { continuation in
            let answer = Answer(continuation)
            read(within: limit, body) { answer.give($0) }
        }
    }

    public static func read<T: Sendable>(
        within limit: TimeInterval, _ body: @escaping @Sendable () -> T,
        then done: @escaping @Sendable (T?) -> Void
    ) {
        let once = Once(done)
        run(once, body, on: queue)
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + limit) {
            guard once.give(nil), let ranOn = once.ranOn else { return }
            fieldLog.notice("clipboard: a read isn't done in time; the reads after it go beside it")
            current.withLock { if $0 === ranOn { $0 = newQueue() } }
        }
    }

    private static func run<T: Sendable>(_ once: Once<T>, _ body: @escaping @Sendable () -> T, on queue: DispatchQueue) {
        queue.async {
            let now = Self.queue
            guard now === queue else { return run(once, body, on: now) }
            guard once.start(on: queue) else { return }
            once.give(body())
        }
    }

    private final class Once<T: Sendable>: @unchecked Sendable {
        private let lock = NSLock()
        private var done: (@Sendable (T?) -> Void)?
        private var started = false
        private var queue: DispatchQueue?

        init(_ done: @escaping @Sendable (T?) -> Void) { self.done = done }

        var ranOn: DispatchQueue? { lock.withLock { queue } }

        func start(on queue: DispatchQueue) -> Bool {
            lock.withLock {
                started = done != nil
                if started { self.queue = queue }
                return started
            }
        }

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

struct PasteboardConnection {
    struct Item {
        let id: PasteboardItemID
        let types: [String]
        let offered: [String]
    }

    private let pasteboard: Pasteboard
    let items: [Item]
    let complete: Bool
    static let besideText: Set<String> = ["com.apple.traditional-mac-plain-text", "public.utf16-plain-text"]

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
            let own = types.contains("public.utf8-plain-text") ? types.filter { !Self.besideText.contains($0) } : types
            return Item(id: id, types: own, offered: offered)
        }
        self.complete = complete
    }

    var types: [String] { items.flatMap(\.types) }
    var offered: [String] { items.flatMap(\.offered) }

    static func named(_ types: [String]) -> [String] {
        types
            + types.compactMap { type in
                type.hasPrefix("dyn.") ? UTType(type)?.tags[UTTagClass(rawValue: "com.apple.nspboard-type")]?.first : nil
            }
    }

    func data(_ item: Item, _ type: String) -> Data? {
        var data: CFData?
        guard PasteboardCopyItemFlavorData(pasteboard, item.id, type as CFString, &data) == noErr else { return nil }
        return data as Data?
    }

    func data(_ type: String) -> Data? {
        for item in items where item.offered.contains(type) {
            if let data = data(item, type) { return data }
        }
        return nil
    }

    func text() -> String? {
        for item in items {
            if item.types.contains("public.utf8-plain-text"), let data = data(item, "public.utf8-plain-text") {
                return String(decoding: data, as: UTF8.self)
            }
            for type in ["public.utf16-plain-text", "public.utf16-external-plain-text"] where item.types.contains(type) {
                if let data = data(item, type),
                    let text = String(data: data, encoding: type == "public.utf16-plain-text" ? .utf16LittleEndian : .utf16)
                {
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
