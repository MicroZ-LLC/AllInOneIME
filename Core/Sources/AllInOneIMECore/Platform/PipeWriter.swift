import Foundation

/// A program's standard input, written in order with no thread waiting in a write (`DispatchIO`: the descriptor is made
/// non-blocking, and written as the pipe has room), never on the caller's thread: a program that doesn't read its input
/// (stuck, or blocked writing output that the caller's thread would be the one to read) holds neither the caller up nor
/// anyone ending the program meanwhile. A question session's process (written while its output is read, and ended from
/// the main thread on Esc) and an MCP server's (`MCPToolList`, ended at its time limit) are written so. Closed once what
/// was queued before has been written (`close`), or at once, what is still to be written dropped (`stop`: the program
/// ended, while something it started that left its group may hold its input open and never read it: nothing of ours,
/// neither the descriptor nor what was queued, is kept for it). A write that fails (the program ended without reading
/// it: EPIPE, no SIGPIPE, the launcher sees to that) drops what is queued after it; so does one that finds
/// `maxWaiting` writes still waiting: the program doesn't read (an agent asking for permission over and over without
/// reading the answers would pile them up for ever).
final class PipeWriter: @unchecked Sendable {
    /// The most writes waiting at a time (each a line; a long question, screenshots and all, is one).
    static let maxWaiting = 256

    private struct State {
        /// Nothing more is queued.
        var closed = false
        /// A write failed: what is queued after it isn't written.
        var broken = false
        /// The writes queued and not yet done.
        var waiting = 0
    }

    private let queue = DispatchQueue(label: "com.allinoneime.pipe-writer")
    private let channel: DispatchIO
    private let state = Locked(initialState: State())

    init(_ handle: FileHandle) {
        // The channel has the descriptor until it is closed and done with it; then the handle closes it, once.
        channel = DispatchIO(type: .stream, fileDescriptor: handle.fileDescriptor, queue: queue,
                             cleanupHandler: { _ in try? handle.close() })
    }

    /// `data` queued, to be written after what was queued before; `failed` runs (on the queue) if writing it fails,
    /// or if it finds `maxWaiting` writes waiting. False, nothing queued, once it is closed.
    @discardableResult
    func write(_ data: Data, failed: @escaping @Sendable () -> Void = {}) -> Bool {
        state.withLock { state in
            guard !state.closed else { return false }
            guard !state.broken else { return true }
            guard state.waiting < Self.maxWaiting else {
                state.broken = true
                channel.close(flags: .stop)
                queue.async(execute: failed)
                return true
            }
            state.waiting += 1
            let bytes = data.withUnsafeBytes { DispatchData(bytes: $0) }
            channel.write(offset: 0, data: bytes, queue: queue) { [self] done, _, error in
                guard done else { return }
                let failing = self.state.withLock { state -> Bool in
                    state.waiting -= 1
                    guard error != 0, !state.broken else { return false }
                    state.broken = true
                    return true
                }
                guard failing else { return }
                channel.close(flags: .stop)
                failed()
            }
            return true
        }
    }

    /// Closed once what was queued before is written (or has failed); returns at once. Nothing is queued after it.
    func close() {
        let first = state.withLock { state in
            defer { state.closed = true }
            return !state.closed
        }
        if first { channel.close() }
    }

    /// Closed now, what is still to be written dropped (no `failed` for it); returns at once. Nothing is queued after it.
    func stop() {
        state.withLock { ($0.closed, $0.broken) = (true, true) }
        channel.close(flags: .stop)
    }
}
