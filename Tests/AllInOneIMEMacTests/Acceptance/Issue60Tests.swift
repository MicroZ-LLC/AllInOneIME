@testable import AllInOneIMEMac
import Foundation
import Testing

@Suite(.serialized)
struct Issue60Tests {
    struct Case: CustomTestStringConvertible, Sendable {
        var file: String
        var line: String
        var testDescription: String { "\(file): \(line)" }

        static let all = [
            Case(file: ".zshrc", line: "/bin/sleep 60 &!"),
            Case(file: ".zprofile", line: "nohup /bin/sleep 60 &"),
        ]
    }

    static let folder = "/issue60/bin"

    static let deadline: TimeInterval = 15

    @Test(arguments: Case.all)
    func aBackgroundJobOfTheStartupFilesDoesNotHangReadingTheLoginShell(_ item: Case) throws {
        _ = ShellEnvironment.login
        let shell = try Issue60Shell(item)
        defer { shell.remove() }

        let result = Issue60Result()
        let started = Date()
        let previous = ProcessInfo.processInfo.environment["SHELL"]
        setenv("SHELL", shell.executable.path, 1)
        Thread.detachNewThread { result.set(ShellEnvironment.loginValues(["PATH"])) }
        shell.waitForJob(timeout: Self.deadline)
        if let previous { setenv("SHELL", previous, 1) } else { unsetenv("SHELL") }

        let values = result.wait(timeout: Self.deadline - Date().timeIntervalSince(started))
        let took = Date().timeIntervalSince(started)
        shell.killJobs()
        _ = result.wait(timeout: 10)

        #expect(shell.jobs.count >= 1, "the startup file's background job didn't start (the test missed its setup)")
        #expect(values != nil, """
            \(item): reading the login shell hadn't ended after \(Int(took)) s: the background job keeps the shell's \
            output open, and the read waits for it to end (60 s) instead of stopping at the \
            \(Int(ShellEnvironment.loginTimeout)) s timeout
            """)
        if let values {
            #expect(values["PATH"]?.hasPrefix(Self.folder + ":") == true,
                    "\(item): the login shell's PATH wasn't read (got \(values["PATH"] ?? "nothing"))")
        }
    }
}

struct Issue60Shell {
    let folder: URL
    var executable: URL { folder.appendingPathComponent("shell") }
    var pids: URL { folder.appendingPathComponent("pids") }

    init(_ item: Issue60Tests.Case) throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("Issue60-\(UUID().uuidString)")
        let dotdir = folder.appendingPathComponent("zdotdir")
        try FileManager.default.createDirectory(at: dotdir, withIntermediateDirectories: true)
        try "#!/bin/sh\nZDOTDIR='\(dotdir.path)' exec /bin/zsh \"$@\"\n"
            .write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        let job = item.line.replacingOccurrences(
            of: "/bin/sleep 60", with: "/bin/sh -c 'echo $$ >> \"\(pids.path)\"; exec /bin/sleep 60'")
        var files = [".zshrc": "export PATH=\"\(Issue60Tests.folder):$PATH\"\n"]
        files[item.file, default: ""] += job + "\n"
        for (name, text) in files {
            try text.write(to: dotdir.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
    }

    var jobs: [Int32] {
        ((try? String(contentsOf: pids, encoding: .utf8)) ?? "").split(separator: "\n").compactMap { Int32($0) }
    }

    func waitForJob(timeout: TimeInterval) {
        let end = Date().addingTimeInterval(timeout)
        while jobs.isEmpty, Date() < end { Thread.sleep(forTimeInterval: 0.05) }
    }

    func killJobs() {
        for pid in jobs { kill(pid, SIGKILL) }
    }

    func remove() {
        killJobs()
        try? FileManager.default.removeItem(at: folder)
    }
}

final class Issue60Result: @unchecked Sendable {
    private let lock = NSLock()
    private let done = DispatchSemaphore(value: 0)
    private var values: [String: String]?

    func set(_ values: [String: String]) {
        lock.withLock { self.values = values }
        done.signal()
    }

    func wait(timeout: TimeInterval) -> [String: String]? {
        if let values = lock.withLock({ self.values }) { return values }
        guard done.wait(timeout: .now() + max(timeout, 0)) == .success else { return nil }
        done.signal()
        return lock.withLock { self.values }
    }
}
