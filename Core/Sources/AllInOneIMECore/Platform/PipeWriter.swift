import Foundation

/// A program's standard input, written in order on a queue of its own, never on the caller's thread: a program that
/// doesn't read its input (stuck, or blocked writing output that the caller's thread would be the one to read) holds
/// neither the caller up nor anyone ending the program meanwhile. A question session's process (written while its
/// output is read, and ended from the main thread on Esc) and an MCP server's (`MCPToolList`, ended at its time limit)
/// are written so. Closed once what was queued before has been written; a write that fails (the program ended without
/// reading it: EPIPE, no SIGPIPE, the launcher sees to that) drops what is queued after it. A write blocked on a program
/// that never reads holds only this queue's thread, until the program is ended.
final class PipeWriter: @unchecked Sendable {
    private let handle: FileHandle
    private let queue = DispatchQueue(label: "com.allinoneime.pipe-writer")
    /// Nothing more is queued.
    private let closed = Locked(initialState: false)
    /// A write failed: what is queued after it isn't written (on `queue` only).
    private var broken = false

    init(_ handle: FileHandle) {
        self.handle = handle
    }

    /// `data` queued, to be written after what was queued before; `failed` runs (on the queue) if writing it fails.
    /// False, nothing queued, once it is closed.
    @discardableResult
    func write(_ data: Data, failed: @escaping @Sendable () -> Void = {}) -> Bool {
        closed.withLock { closed in
            guard !closed else { return false }
            queue.async { [self] in
                guard !broken else { return }
                do { try handle.write(contentsOf: data) } catch {
                    broken = true
                    failed()
                }
            }
            return true
        }
    }

    /// Closed once what was queued before is written (or has failed); returns at once. Nothing is queued after it.
    func close() {
        closed.withLock { closed in
            guard !closed else { return }
            closed = true
            queue.async { [handle] in try? handle.close() }
        }
    }
}
