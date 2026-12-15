import AllInOneIMECore
import Foundation
import Testing

// What the tests of 0.7.8's freeze audit, part C (the AuditC*Tests files), share: the input method's sources read
// without comments (its executable target can't be linked into a test, as HangSuspectsWiringTests reads them) and where
// in them a call runs; waiting with the main thread free; what holds a background thread up, never for long.

/// The input method's sources, and whether a call in them runs off the main thread as written: inside a block a global
/// queue, a queue of its own (`queue.async`, `audioQueue.async`) or a detached task runs, the innermost such block
/// deciding (a `DispatchQueue.main.async` inside a queue's block is back on the main thread).
enum AuditCSource {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// The Swift source at `path` (from the repository's root) without comments.
    static func code(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

    /// `code` from the first `start` to the brace closing the first block opened after it (a function's body, a
    /// property's, a closure's).
    static func block(_ code: String, _ start: String) throws -> String {
        let begin = try #require(code.range(of: start), "no \(start)")
        return try block(code, from: begin.lowerBound)
    }

    /// `code` from `begin` to the brace closing the first block opened after it.
    static func block(_ code: String, from begin: String.Index) throws -> String {
        let open = try #require(code[begin...].firstIndex(of: "{"), "no block after \(code[begin...].prefix(80))")
        var depth = 0
        var index = open
        while index < code.endIndex {
            if code[index] == "{" { depth += 1 }
            if code[index] == "}" {
                depth -= 1
                if depth == 0 { return String(code[begin...index]) }
            }
            index = code.index(after: index)
        }
        Issue.record("its braces don't close: \(code[begin...].prefix(80))")
        return String(code[begin...])
    }

    /// Where `needle` starts in `code`, each time.
    static func positions(of needle: String, in code: String) -> [String.Index] {
        var found: [String.Index] = []
        var rest = code.startIndex..<code.endIndex
        while let range = code.range(of: needle, range: rest) {
            found.append(range.lowerBound)
            rest = range.upperBound..<code.endIndex
        }
        return found
    }

    /// The opening of each block of `code` that encloses `position`, innermost last: its line up to its `{` (with the
    /// line before, where this one goes on from it: `DispatchQueue.global()` and `.async {` on two lines).
    static func openers(of position: String.Index, in code: String) -> [String] {
        var open: [String.Index] = []
        var index = code.startIndex
        while index < position {
            if code[index] == "{" { open.append(index) }
            if code[index] == "}" { _ = open.popLast() }
            index = code.index(after: index)
        }
        return open.map { brace in
            let lineStart = code[..<brace].lastIndex(of: "\n").map { code.index(after: $0) } ?? code.startIndex
            let line = String(code[lineStart...brace])
            guard line.trimmingCharacters(in: .whitespaces).hasPrefix("."), lineStart > code.startIndex else { return line }
            let previousEnd = code.index(before: lineStart)
            let previousStart = code[..<previousEnd].lastIndex(of: "\n").map { code.index(after: $0) } ?? code.startIndex
            return String(code[previousStart..<previousEnd]) + line
        }
    }

    /// Whether a block opened by `opener` runs on the main thread (true), off it (false), or where the block around it
    /// does (nil: an `if`, a `for`, a closure run where it's given). A plain `Task {` counts as the main thread's: it
    /// runs on the main actor where it's started there.
    static func onMainThread(_ opener: String) -> Bool? {
        if opener.contains("DispatchQueue.main") || opener.contains("MainActor")
            || opener.range(of: #"\bTask\s*(\(|\{)"#, options: .regularExpression) != nil { return true }
        if opener.contains("Task.detached")
            || opener.range(of: #"\.async(After)?\s*(\(|\{)"#, options: .regularExpression) != nil { return false }
        return nil
    }

    /// Whether what is at `position` in `code` runs off the main thread as written (see `onMainThread`).
    static func isOffMain(_ position: String.Index, in code: String) -> Bool {
        for opener in openers(of: position, in: code).reversed() {
            if let main = onMainThread(opener) { return !main }
        }
        return false
    }

    /// Whether what is at `position` in `code` runs in a block of a queue whose name contains `queue` (`audioQueue`).
    static func isOn(_ queue: String, _ position: String.Index, in code: String) -> Bool {
        for opener in openers(of: position, in: code).reversed() {
            if let main = onMainThread(opener) { return !main && opener.contains(queue) }
        }
        return false
    }

    /// The lines of `code` that have `needle` and don't run off the main thread as written.
    static func linesOnMainThread(with needle: String, in code: String) -> [String] {
        positions(of: needle, in: code).filter { !isOffMain($0, in: code) }.map { line(at: $0, in: code) }
    }

    /// The line of `code` at `position`, trimmed.
    static func line(at position: String.Index, in code: String) -> String {
        let start = code[..<position].lastIndex(of: "\n").map { code.index(after: $0) } ?? code.startIndex
        let end = code[position...].firstIndex(of: "\n") ?? code.endIndex
        return code[start..<end].trimmingCharacters(in: .whitespaces)
    }
}

/// Waiting in a test on the main thread, the main queue free meanwhile (what the code under test hands back runs there).
@MainActor
enum AuditCWait {
    /// Whether `condition` holds within `seconds` (never a hang: false after them), asked every 10 ms.
    static func eventually(within seconds: TimeInterval = 3, _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() {
            if Date() >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return true
    }

    /// A while with the main queue free: what was handed back to it has run, where nothing can be waited for (something
    /// that mustn't happen).
    static func settle(_ milliseconds: Int = 200) async {
        try? await Task.sleep(for: .milliseconds(milliseconds))
    }
}

/// Holds the background thread that waits on it until it is opened, two seconds at most: a test that fails never hangs,
/// nor holds a queue other tests share for long.
final class AuditCGate: Sendable {
    private let opened = Locked(initialState: false)

    func open() { opened.withLock { $0 = true } }

    func wait(atMost seconds: TimeInterval = 2) {
        let deadline = Date().addingTimeInterval(seconds)
        while !opened.withLock({ $0 }), Date() < deadline { usleep(1_000) }
    }
}

/// What ran (a lookup, a read): how often, and how often on the main thread. Told from any thread.
final class AuditCRuns: Sendable {
    private let state = Locked(initialState: (count: 0, onMain: 0))

    func ran() {
        let main = Thread.isMainThread
        state.withLock {
            $0.count += 1
            if main { $0.onMain += 1 }
        }
    }

    var count: Int { state.withLock { $0.count } }
    var onMainThread: Int { state.withLock { $0.onMain } }
}
