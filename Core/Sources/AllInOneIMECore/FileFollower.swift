import Foundation

/// A file the main thread reads on each key (the jargon list: `LiveJargon`), followed off the main thread: its date
/// looked at at most every `interval` (at once for another file), and read again (`read`) only when it changed. Asked
/// (`value`), it gives the value as last read, at once; nil until the first read is in. The file is the user's choice,
/// maybe on a network volume or in iCloud Drive, where even a look at its date can take long. Any thread may ask. Its
/// date as `date` tells it (`FileFollower.modificationDate` by default; a shell's own, matching what it passes `take`).
public final class FileFollower<Value: Sendable>: Sendable {
    /// What was read of a file elsewhere, when its date was `date` (`take`); `id`: which take.
    private struct Taken {
        let url: URL, date: Date?, value: Value, id: Int
    }

    private struct State {
        /// The file as last read: its date then, and what was read.
        var current: (url: URL, date: Date?, value: Value)?
        /// A read made elsewhere (`take`), given once a look found the file unchanged since.
        var taken: Taken?
        var takes = 0
        /// The file last asked for; when it was last looked at; whether a look is under way.
        var following: URL?
        var lastLook = Date.distantPast
        var looking = false

        /// `url` asked for: another file than before is looked at at once.
        mutating func follow(_ url: URL) {
            if following != url { (following, lastLook) = (url, .distantPast) }
        }
    }

    private let interval: TimeInterval
    private let date: @Sendable (URL) -> Date?
    private let read: @Sendable (URL) -> Value
    private let state = Locked(initialState: State())

    public init(every interval: TimeInterval, date: @escaping @Sendable (URL) -> Date? = FileFollower.modificationDate,
                read: @escaping @Sendable (URL) -> Value) {
        self.interval = interval
        self.date = date
        self.read = read
    }

    /// A file's modification date as `FileManager` gives it; nil: none there.
    @Sendable public static func modificationDate(_ url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    /// `url`'s value as last read (nil: not read yet); looked at again off the calling thread when `interval` has passed
    /// since the last look, or at once for another file than before.
    public func value(_ url: URL) -> Value? {
        let (value, look) = state.withLock { state -> (Value?, Bool) in
            state.follow(url)
            let look = !state.looking && Date().timeIntervalSince(state.lastLook) >= interval
            return (state.current.flatMap { $0.url == url ? $0.value : nil }, look)
        }
        if look { self.look(url) }
        return value
    }

    /// What was read of `url` elsewhere (off the main thread, at launch), when its date was `date`: the value once a look
    /// finds the file unchanged since, never read again then; else the file is read anew.
    public func take(_ url: URL, date: Date?, value: Value) {
        let look = state.withLock { state -> Bool in
            state.takes += 1
            state.taken = Taken(url: url, date: date, value: value, id: state.takes)
            state.follow(url)
            return !state.looking
        }
        if look { self.look(url) }
    }

    /// A look at `url` on a background queue: read where it changed since its value (or was never read).
    private func look(_ url: URL) {
        let (known, taken) = state.withLock { state -> ((date: Date?, has: Bool), Taken?) in
            (state.looking, state.lastLook) = (true, Date())
            let known = state.current.flatMap { $0.url == url ? (date: $0.date, has: true) : nil } ?? (nil, false)
            return (known, state.taken.flatMap { $0.url == url ? $0 : nil })
        }
        let (read, dateOf) = (self.read, self.date)
        DispatchQueue.global(qos: .utility).async {
            let date = dateOf(url)
            var found: (date: Date?, value: Value)?
            if let taken, taken.date == date {
                found = (date, taken.value)
            } else if !known.has || known.date != date {
                found = (date, read(url))
            }
            self.state.withLock { state in
                state.looking = false
                if let id = taken?.id, state.taken?.id == id { state.taken = nil }
                if let found { state.current = (url, found.date, found.value) }
                // Another file asked for meanwhile, or one taken: looked at with the next ask.
                if state.following != url || state.taken != nil { state.lastLook = .distantPast }
            }
        }
    }
}
