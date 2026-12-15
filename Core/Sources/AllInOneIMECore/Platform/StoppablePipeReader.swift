import Foundation

/// A program's output (or standard error) read as it comes, on a queue of its own, with no thread waiting in a read:
/// each piece to `read`, in order, then `ended`, once, at its end or once stopped (`stop`). Stopped, nothing more is read
/// and our end of the pipe is closed, after a read under way if there is one (never under it: the descriptor could be
/// another file's by then): something the program started that left its group, holding the pipe open for as long as it
/// runs (`ProcessClaudeSessionLauncher`'s `PipedEnd`), holds neither a thread nor a descriptor of ours meanwhile.
final class StoppablePipeReader: @unchecked Sendable {
    private let source: any DispatchSourceRead

    init(_ handle: FileHandle, read: @escaping @Sendable (Data) -> Void, ended: @escaping @Sendable () -> Void) {
        let source = DispatchSource.makeReadSource(fileDescriptor: handle.fileDescriptor,
                                                   queue: DispatchQueue(label: "com.allinoneime.pipe-reader"))
        // The source keeps itself (in its handler) until it is cancelled, which lets go of its handlers.
        source.setEventHandler {
            // Readable: what is there now, none at its end; never a wait.
            let chunk = handle.availableData
            if chunk.isEmpty { source.cancel() } else { read(chunk) }
        }
        // After the last event handler has returned, never during one.
        source.setCancelHandler {
            try? handle.close()
            ended()
        }
        self.source = source
        source.resume()
    }

    /// Nothing more is read, our end is closed and `ended` told (at once, or as the read under way returns).
    func stop() { source.cancel() }
}
