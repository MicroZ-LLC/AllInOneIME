import Darwin
import Foundation
import os
import Testing

enum TestScratch {
    @TaskLocal static var suite: SuiteFolders?

    static func temporary(_ name: String) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        removeWithSuite(url)
        return url
    }

    static func temporary(_ name: String, isDirectory: Bool) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name, isDirectory: isDirectory)
        removeWithSuite(url)
        return url
    }

    static func removeWithSuite(_ url: URL) {
        guard let path = topFolder(of: url) else { return }
        suite?.add(path)
        RunFolders.shared.add(path)
    }

    static func removeWithRun(_ url: URL) {
        guard let path = topFolder(of: url) else { return }
        RunFolders.shared.add(path)
    }

    static func topFolder(of url: URL) -> String? {
        let temporary = FileManager.default.temporaryDirectory.standardizedFileURL
        let (parents, parts) = (temporary.pathComponents, url.standardizedFileURL.pathComponents)
        guard parts.count > parents.count, Array(parts.prefix(parents.count)) == parents else { return nil }
        return temporary.appendingPathComponent(parts[parents.count]).path
    }

    final class SuiteFolders: Sendable {
        private let paths = OSAllocatedUnfairLock(initialState: Set<String>())

        func add(_ path: String) { paths.withLock { _ = $0.insert(path) } }

        func removeAll() {
            for path in paths.withLock({ $0 }) { try? FileManager.default.removeItem(atPath: path) }
        }
    }

    private final class RunFolders: Sendable {
        static let shared = RunFolders()
        private let paths = OSAllocatedUnfairLock(initialState: Set<String>())
        private let remover = try? RemoverAfterDeath()

        private init() { atexit { RunFolders.shared.removeAll() } }

        func add(_ path: String) {
            guard paths.withLock({ $0.insert(path).inserted }) else { return }
            remover?.add(path)
        }

        private func removeAll() {
            for path in paths.withLock({ $0 }) { try? FileManager.default.removeItem(atPath: path) }
        }
    }
}

final class RemoverAfterDeath: Sendable {
    private static let script = """
        trap '' HUP INT TERM
        paths=$(cat)
        remove() {
            printf '%s\\n' "$paths" | while IFS= read -r path; do
                [ -n "$path" ] && [ -e "$path" ] || continue
                rm -rf -- "$path"
                echo removed
            done
        }
        [ -n "$(remove)" ] || exit 0
        for wait in 2 5 10 20 40; do sleep "$wait"; remove; done
        """
    private let writer: FileHandle

    init() throws {
        let (process, pipe) = (Process(), Pipe())
        writer = pipe.fileHandleForWriting
        _ = fcntl(writer.fileDescriptor, F_SETFD, FD_CLOEXEC)
        _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", Self.script]
        process.currentDirectoryURL = URL(fileURLWithPath: "/")
        (process.standardInput, process.standardOutput, process.standardError) = (pipe, FileHandle.nullDevice, FileHandle.nullDevice)
        try process.run()
    }

    func add(_ path: String) { try? writer.write(contentsOf: Data((path + "\n").utf8)) }

    func ownerDied() { try? writer.close() }
}

struct RemovesItsScratch: SuiteTrait, TestScoping {
    var isRecursive: Bool { false }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        let folders = TestScratch.SuiteFolders()
        defer { folders.removeAll() }
        try await TestScratch.$suite.withValue(folders) { try await function() }
    }
}

extension Trait where Self == RemovesItsScratch {
    static var removesItsScratch: Self { Self() }
}
