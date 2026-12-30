import AllInOneIMECore
import Foundation
import Testing

enum AuditCSource {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func code(_ path: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in line.range(of: "//").map { line[..<$0.lowerBound] } ?? line }
            .joined(separator: "\n")
    }

    static func block(_ code: String, _ start: String) throws -> String {
        let begin = try #require(code.range(of: start), "no \(start)")
        return try block(code, from: begin.lowerBound)
    }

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

    static func positions(of needle: String, in code: String) -> [String.Index] {
        var found: [String.Index] = []
        var rest = code.startIndex..<code.endIndex
        while let range = code.range(of: needle, range: rest) {
            found.append(range.lowerBound)
            rest = range.upperBound..<code.endIndex
        }
        return found
    }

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

    static func onMainThread(_ opener: String) -> Bool? {
        if opener.contains("DispatchQueue.main") || opener.contains("MainActor")
            || opener.range(of: #"\bTask\s*(\(|\{)"#, options: .regularExpression) != nil { return true }
        if opener.contains("Task.detached")
            || opener.range(of: #"\.async(After)?\s*(\(|\{)"#, options: .regularExpression) != nil { return false }
        return nil
    }

    static func isOffMain(_ position: String.Index, in code: String) -> Bool {
        for opener in openers(of: position, in: code).reversed() {
            if let main = onMainThread(opener) { return !main }
        }
        return false
    }

    static func isOn(_ queue: String, _ position: String.Index, in code: String) -> Bool {
        for opener in openers(of: position, in: code).reversed() {
            if let main = onMainThread(opener) { return !main && opener.contains(queue) }
        }
        return false
    }

    static func linesOnMainThread(with needle: String, in code: String) -> [String] {
        positions(of: needle, in: code).filter { !isOffMain($0, in: code) }.map { line(at: $0, in: code) }
    }

    static func line(at position: String.Index, in code: String) -> String {
        let start = code[..<position].lastIndex(of: "\n").map { code.index(after: $0) } ?? code.startIndex
        let end = code[position...].firstIndex(of: "\n") ?? code.endIndex
        return code[start..<end].trimmingCharacters(in: .whitespaces)
    }
}

@MainActor
enum AuditCWait {
    static func eventually(within seconds: TimeInterval = 30, _ condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() {
            if Date() >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return true
    }

    static func untilStarted(_ started: () -> Bool, _ start: () -> Void) async -> Bool {
        for _ in 0..<40 {
            start()
            if await eventually(within: 1, started) { return true }
        }
        return false
    }

    static func settle(_ milliseconds: Int = 200) async {
        try? await Task.sleep(for: .milliseconds(milliseconds))
    }
}

final class AuditCGate: Sendable {
    private let opened = Locked(initialState: false)

    func open() { opened.withLock { $0 = true } }

    func wait(atMost seconds: TimeInterval = 60) {
        let deadline = Date().addingTimeInterval(seconds)
        while !opened.withLock({ $0 }), Date() < deadline { usleep(1_000) }
    }
}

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
