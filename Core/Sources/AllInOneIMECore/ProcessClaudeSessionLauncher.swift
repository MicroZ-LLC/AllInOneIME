import Foundation

/// Starts `claude` with the core's `ProcessLauncher` (`Platform.current.processes`): its standard input and output
/// piped, the output read line by line on a queue of its own (`StoppablePipeReader`); its end told by its termination
/// handler (`LaunchSpec.onExit`), never `waitUntilExit` on a dispatch thread, which sometimes never returns (a program
/// that exited would count as running: a sign-in check found signed out, a question waiting for a process long gone).
/// Its end (`exited`) is told once it has ended and its output has been read to its end; once it was killed (SIGKILL
/// to its group, `ClaudeSessionProcess.kill`; one asked to end is, after `ClaudeSessionManager.handOffGrace`, unless by
/// then its end was told and nothing of its group runs), as soon as it has ended itself: something it started that left
/// its group may hold its output open for as long as it runs, which the signal doesn't reach (`PipedEnd`).
/// `executable`: where `claude` is (nil: not installed); `environment`: what it runs with (on the Mac the login shell's);
/// `processes`: nil, the platform's as it starts. One found that won't launch (gone since, not executable) throws
/// `ClaudeSessionError.cannotLaunch`, saying why (`launchFailure`).
public struct ProcessClaudeSessionLauncher: ClaudeSessionLauncher {
    public var processes: (any ProcessLauncher)?
    public var executable: @Sendable () -> URL?
    public var environment: @Sendable () -> [String: String]

    public init(processes: (any ProcessLauncher)? = nil, executable: @escaping @Sendable () -> URL?,
                environment: @escaping @Sendable () -> [String: String]) {
        self.processes = processes
        self.executable = executable
        self.environment = environment
    }

    public func installed() -> Bool { (processes ?? Platform.current.processes).canLaunch && executable() != nil }

    public func startEnvironment() -> [String: String] { environment() }

    public func resolved() -> ProcessClaudeSessionLauncher {
        let (environment, executable) = (environment(), executable())
        var copy = self
        (copy.environment, copy.executable) = ({ environment }, { executable })
        return copy
    }

    public func start(_ arguments: [String], in directory: URL, output: @escaping @Sendable (Data) -> Void,
                      exited: @escaping @Sendable (Int32, String) -> Void) throws -> any ClaudeSessionProcess {
        let processes = processes ?? Platform.current.processes
        guard processes.canLaunch, let executable = executable() else { throw ClaudeSessionError.notInstalled }
        let input = Pipe(), out = Pipe(), errors = Pipe()
        let writer = PipeWriter(input.fileHandleForWriting)
        let errorTail = Locked(initialState: Data())
        let errorsRead = DispatchSemaphore(value: 0)
        let readers = Locked<[StoppablePipeReader]>(initialState: [])
        let end = PipedEnd { status, givenUp in
            // Its output given up, standard error likely is too (held open by the same process): what it said by now.
            _ = errorsRead.wait(timeout: .now() + (givenUp ? 0.1 : 2))
            // Told: nothing of it is read or written any more, our ends of its pipes closed, whatever still holds them
            // open, what was still to be written to it dropped.
            for reader in readers.withLock({ $0 }) { reader.stop() }
            writer.stop()
            let message = String(decoding: errorTail.withLock { $0 }, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            exited(status, String(message.split(whereSeparator: \.isNewline).last ?? ""))
        }
        let launched: any LaunchedProcess
        do {
            launched = try processes.launch(LaunchSpec(executable: executable, arguments: arguments, environment: environment(),
                                                       directory: directory, standardInput: .pipe(input),
                                                       standardOutput: .pipe(out), standardError: .pipe(errors),
                                                       onExit: { end.processEnded(status: $0.terminationStatus) }))
        } catch {
            throw ClaudeSessionError.cannotLaunch(Self.launchFailure(executable, error))
        }
        // Read as they come, no thread waiting in a read (`StoppablePipeReader`), for as long as the process runs (a
        // session's, many minutes); stopped once its end is told (`PipedEnd`), what is read meanwhile dropped: something
        // it started that left its group may hold them open for as long as it runs.
        let buffer = Locked(initialState: Data())
        readers.withLock { readers in
            readers.append(StoppablePipeReader(errors.fileHandleForReading, read: { chunk in
                errorTail.withLock { $0 = ($0 + chunk).suffix(600) }
            }, ended: { errorsRead.signal() }))
            readers.append(StoppablePipeReader(out.fileHandleForReading, read: { chunk in
                guard !end.givenUp else { return }
                let lines = buffer.withLock { buffer -> [Data] in
                    buffer.append(chunk)
                    var lines: [Data] = []
                    while let newline = buffer.firstIndex(of: 0x0A) {
                        lines.append(Data(buffer[buffer.startIndex..<newline]))
                        buffer.removeSubrange(buffer.startIndex...newline)
                    }
                    return lines
                }
                for line in lines where !line.isEmpty && !end.givenUp { output(line) }
            }, ended: { end.outputEnded() }))
        }
        return PipedClaudeProcess(process: launched, input: writer, end: end)
    }

    /// Why `executable` didn't launch (`error`, the launcher's): not there, not executable, else what the launcher said
    /// (Foundation's `Process` says a file that is there but not executable "doesn't exist").
    static func launchFailure(_ executable: URL, _ error: Error) -> String {
        let path = executable.path
        if !FileManager.default.fileExists(atPath: path) { return tr("找不到程序 \(path)", "Program not found: \(path)") }
        if !FileManager.default.isExecutableFile(atPath: path) { return tr("\(path) 没有执行权限", "\(path) isn't executable") }
        return error.localizedDescription
    }
}

/// How a process `ProcessClaudeSessionLauncher` started has ended, told once (its `exited`): once the process has ended
/// and its output was read to its end; once it was killed (`killed`), as soon as the process itself has ended (its
/// termination handler ran: it was reaped), whatever still holds its output open: something it started that left its
/// group, which the SIGKILL didn't reach and which may run for ever. Its output (and standard error) is given up then:
/// not read any further.
private final class PipedEnd: @unchecked Sendable {
    private struct State {
        var status: Int32?
        var outputEnded = false
        var killed = false
        var told = false
        var givenUp = false
    }

    private let state = Locked(initialState: State())
    /// Tells it (on a thread of its own): its exit status, and whether its output was given up.
    private let tell: @Sendable (_ status: Int32, _ givenUp: Bool) -> Void

    init(tell: @escaping @Sendable (_ status: Int32, _ givenUp: Bool) -> Void) {
        self.tell = tell
    }

    /// Its end is told already.
    var told: Bool { state.withLock { $0.told } }
    /// Its output (and standard error) isn't read any more: its end was told before they ended.
    var givenUp: Bool { state.withLock { $0.givenUp } }

    /// The process itself ended (its termination handler), with `status`.
    func processEnded(status: Int32) { update { $0.status = status } }
    /// Its output was read to its end.
    func outputEnded() { update { $0.outputEnded = true } }
    /// It was killed, with what it started (SIGKILL to its group).
    func killed() { update { $0.killed = true } }

    private func update(_ change: (inout State) -> Void) {
        let told = state.withLock { state -> (status: Int32, givenUp: Bool)? in
            change(&state)
            guard !state.told, let status = state.status, state.outputEnded || state.killed else { return nil }
            state.told = true
            state.givenUp = !state.outputEnded
            return (status, state.givenUp)
        }
        guard let told else { return }
        Thread.detachNewThread { [tell] in tell(told.status, told.givenUp) }
    }
}

/// Its standard input is written on a queue of its own (`PipeWriter`), never on the thread that sends: a process that
/// doesn't read it (stuck; or writing output while the thread that reads that output is the one sending, an ACP agent's
/// queued prompt) holds neither that thread up, nor `terminate` and `kill`, which never wait for a write. Once its end is
/// told, what is still to be written is dropped (`PipedEnd`).
private final class PipedClaudeProcess: ClaudeSessionProcess, @unchecked Sendable {
    let process: any LaunchedProcess
    private let input: PipeWriter
    private let end: PipedEnd

    init(process: any LaunchedProcess, input: PipeWriter, end: PipedEnd) {
        self.process = process
        self.input = input
        self.end = end
    }

    /// Queued; throws once its input is closed. A write that fails (it ended, or closed its input; or it left
    /// `PipeWriter.maxWaiting` writes unread) ends it: its exit says the rest (`ClaudeSessionManager`'s `exited`, with
    /// its status and what it said on stderr).
    func send(_ line: Data) throws {
        guard input.write(line, failed: { [weak self] in self?.terminate() }) else { throw CocoaError(.fileWriteUnknown) }
    }

    func closeInput() { input.close() }

    /// Asked to end (SIGTERM to its group); killed after `ClaudeSessionManager.handOffGrace` unless by then its end was
    /// told and nothing of its group runs. Its end not told: it may have ended at once while something it started that
    /// left its group holds its output open, and its end, which waits for that output's end until it is killed
    /// (`PipedEnd`), would never be told. Its end told: something in its group that ignores SIGTERM may still run after
    /// it ended (`isRunning`, its group's). The one timer that kills it: the manager starts none.
    func terminate() {
        closeInput()
        process.terminate()
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + ClaudeSessionManager.handOffGrace) { [self] in
            if !end.told || isRunning { kill() }
        }
    }

    /// Killed with what is in its group (SIGKILL); its end is told as soon as it has ended itself (`PipedEnd`).
    func kill() {
        closeInput()
        process.kill()
        end.killed()
    }

    var isRunning: Bool { process.treeIsRunning }
}
