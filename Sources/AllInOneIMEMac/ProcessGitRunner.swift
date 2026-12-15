import Foundation
import AllInOneIMECore

/// The real git: /usr/bin/git (which runs the one of Xcode or the command line tools), in `environment`
/// (`ExtensionSources.gitEnvironment`), started in a session of its own: no controlling terminal (ssh can't ask for a
/// host key or a password, even when the command line runs it from Terminal), stdin closed, and stopped after `timeout`
/// with everything it started (its process group).
public struct ProcessGitRunner: GitRunning {
    public var executable: URL
    public var environment: [String: String]
    public var timeout: TimeInterval
    /// Where Xcode or the command line tools may be (`DeveloperTools.folders`): without them, /usr/bin/git only offers
    /// to install them, so it isn't run.
    public var developerFolders: [String]

    public init(executable: URL = URL(fileURLWithPath: "/usr/bin/git"), environment: [String: String],
                timeout: TimeInterval = ExtensionSources.timeout, developerFolders: [String] = DeveloperTools.folders) {
        self.executable = executable
        self.environment = environment
        self.timeout = timeout
        self.developerFolders = developerFolders
    }

    /// The user's git: the login shell's environment and SSH agent. Slow the first time (the login shell is read): off
    /// the main thread.
    public static func user() async -> ProcessGitRunner {
        ProcessGitRunner(environment: ExtensionSources.gitEnvironment(base: ShellEnvironment.current, login: ShellEnvironment.login))
    }

    public func run(_ arguments: [String], in directory: URL?) async throws -> GitResult {
        if executable.path == "/usr/bin/git", !DeveloperTools.installed(in: developerFolders) {
            throw ExtensionSourceError.gitNotInstalled
        }
        let (executable, environment, timeout) = (self.executable, self.environment, self.timeout)
        return try await withCheckedThrowingContinuation { continuation in
            Self.onThreadOfItsOwn {
                continuation.resume(with: Result {
                    try Self.runNow(executable, arguments, directory: directory ?? CorePaths.home,
                                    environment: environment, timeout: timeout)
                })
            }
        }
    }

    static func runNow(_ executable: URL, _ arguments: [String], directory: URL, environment: [String: String],
                       timeout: TimeInterval, captured: Captured = Captured()) throws -> GitResult {
        let out = Pipe(), err = Pipe()
        var attributes: posix_spawnattr_t?
        posix_spawnattr_init(&attributes)
        defer { posix_spawnattr_destroy(&attributes) }
        // A new session: no controlling terminal, and a process group of its own to stop. Every signal back to its
        // default and none blocked: the input method ignores SIGTERM and SIGPIPE, and git, inheriting that, would wait
        // forever at exit for an upload-pack its SIGTERM can't stop. Only stdin, stdout and stderr are passed on.
        var defaults = sigset_t()
        sigfillset(&defaults)
        posix_spawnattr_setsigdefault(&attributes, &defaults)
        var none = sigset_t()
        sigemptyset(&none)
        posix_spawnattr_setsigmask(&attributes, &none)
        posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETSID | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_CLOEXEC_DEFAULT))
        var files: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&files)
        defer { posix_spawn_file_actions_destroy(&files) }
        posix_spawn_file_actions_addopen(&files, 0, "/dev/null", O_RDONLY, 0)
        posix_spawn_file_actions_adddup2(&files, out.fileHandleForWriting.fileDescriptor, 1)
        posix_spawn_file_actions_adddup2(&files, err.fileHandleForWriting.fileDescriptor, 2)
        posix_spawn_file_actions_addchdir_np(&files, directory.path)
        let argv: [UnsafeMutablePointer<CChar>?] = ([executable.path] + arguments).map { strdup($0) } + [nil]
        let envp: [UnsafeMutablePointer<CChar>?] = environment.map { strdup($0.key + "=" + $0.value) } + [nil]
        defer {
            argv.forEach { free($0) }
            envp.forEach { free($0) }
        }
        var pid: pid_t = 0
        let spawned = posix_spawn(&pid, executable.path, &files, &attributes, argv, envp)
        try? out.fileHandleForWriting.close()
        try? err.fileHandleForWriting.close()
        guard spawned == 0 else {
            throw ExtensionSourceError.git("Can't start \(executable.path): \(String(cString: strerror(spawned)))")
        }
        let reading = DispatchGroup()
        for (pipe, isError) in [(out, false), (err, true)] {
            reading.enter()
            // As it comes, not to the end of the pipe first: something git starts in the background (a credential
            // cache's daemon) may hold the pipe open long after git has exited, and what git printed is kept even so.
            Self.onThreadOfItsOwn {
                captured.read(pipe.fileHandleForReading, error: isError)
                reading.leave()
            }
        }
        let (exited, exit) = waitForExit(pid)
        if exited.wait(timeout: .now() + timeout) == .timedOut {
            _ = captured.take()  // discard further output even while stopping the group
            // Its whole group (ssh and whatever else it started).
            kill(-pid, SIGTERM)
            if exited.wait(timeout: .now() + 1) == .timedOut {
                kill(-pid, SIGKILL)
                _ = exited.wait(timeout: .now() + 1)
            }
            _ = reading.wait(timeout: .now() + 1)
            throw ExtensionSourceError.timedOut(timeout)
        }
        // The pipes end at once, unless something git left running holds them: then what was read is what git printed.
        _ = reading.wait(timeout: .now() + Self.pipesAfterExit)
        let (output, errors) = captured.take()
        if let failure = exit.failure() {
            throw ExtensionSourceError.git("Couldn't wait for \(executable.lastPathComponent): \(String(cString: strerror(failure)))")
        }
        let raw = exit.get()
        let status = (raw & 0x7f) == 0 ? (raw >> 8) & 0xff : 128 + (raw & 0x7f)
        return GitResult(status: status, output: String(decoding: output, as: UTF8.self), errors: String(decoding: errors, as: UTF8.self))
    }

    /// `child`'s exit waited for on a thread of its own: signalled once it has ended, with how.
    private static func waitForExit(_ child: pid_t) -> (DispatchSemaphore, ExitStatus) {
        let exited = DispatchSemaphore(value: 0)
        let exit = ExitStatus()
        onThreadOfItsOwn {
            var status: Int32 = 0
            var result = waitpid(child, &status, 0)
            while result == -1, errno == EINTR { result = waitpid(child, &status, 0) }
            if result == -1 { exit.fail(errno) } else { exit.set(status) }
            exited.signal()
        }
        return (exited, exit)
    }

    /// `work`, which waits (for git, its output, its exit), on a thread of its own, not one of GCD's: a process gets 64 of
    /// those, a git call here holds four, and with many calls at once (the tests run dozens) a call waited for a free
    /// one, its timeout counting only from then.
    private static func onThreadOfItsOwn(_ work: @escaping @Sendable () -> Void) {
        let thread = Thread(block: work)
        thread.qualityOfService = .utility
        thread.start()
    }

    /// How long the pipes are read once git has exited before what was read is all it printed (`ProcessOutput`'s rule).
    static let pipesAfterExit: TimeInterval = 1

    /// What the two pipes held, read on two threads as it comes. Once taken, what they still read (a background job
    /// left holding them) is dropped.
    final class Captured: @unchecked Sendable {
        private let lock = NSLock()
        private var output = Data(), errors = Data()
        private var taken = false
        /// `handle` (standard output, or standard error: `error`) read to its end, a chunk at a time.
        func read(_ handle: FileHandle, error: Bool) {
            while true {
                let chunk = handle.availableData
                if chunk.isEmpty { return }
                add(chunk, error: error)
            }
        }
        func add(_ data: Data, error: Bool) {
            lock.withLock {
                guard !taken else { return }
                if error { errors.append(data) } else { output.append(data) }
            }
        }
        func take() -> (Data, Data) {
            lock.withLock {
                taken = true
                defer { (output, errors) = (Data(), Data()) }
                return (output, errors)
            }
        }
    }

    /// How it ended: its wait status, or the error waiting for it gave (errno).
    private final class ExitStatus: @unchecked Sendable {
        private let lock = NSLock()
        private var value: Int32 = 0
        private var error: Int32?
        func set(_ status: Int32) { lock.withLock { value = status } }
        func fail(_ code: Int32) { lock.withLock { error = code } }
        func get() -> Int32 { lock.withLock { value } }
        func failure() -> Int32? { lock.withLock { error } }
    }
}
