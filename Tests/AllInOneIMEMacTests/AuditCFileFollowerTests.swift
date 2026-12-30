import AllInOneIMEMac
import Foundation
import Testing

@MainActor
struct AuditCFileFollowerTests {
    static func folder() throws -> URL {
        let folder = TestScratch.temporary("auditc-follower-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    static func write(_ text: String, to url: URL, modified date: Date) throws {
        let whole = url.appendingPathExtension("new")
        try Data(text.utf8).write(to: whole)
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: whole.path)
        guard rename(whole.path, url.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
    }

    static let modified = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func aReadThatWaitsNeverHoldsTheMainThread() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("jargon.txt")
        try Self.write("one", to: file, modified: Self.modified)
        let runs = AuditCRuns(), gate = AuditCGate()
        defer { gate.open() }
        let follower = FileFollower<String>(every: 0.2) { url in
            runs.ran()
            gate.wait()
            return auditCText(url)
        }
        let asked = Date()
        let first = follower.value(file)
        let took = Date().timeIntervalSince(asked)
        #expect(first == nil, "a value before the file was read")
        #expect(took < 0.5, "waited \(took) s for the read")
        #expect(await AuditCWait.eventually { runs.count == 1 }, "never read")
        let meanwhile = follower.value(file)
        #expect(meanwhile == nil, "a value before the read was done")
        gate.open()
        #expect(await AuditCWait.eventually { follower.value(file) == "one" }, "the value read never came")
        #expect(runs.onMainThread == 0, "read on the main thread")
    }

    @Test func aChangedFileIsReadAgainAfterTheInterval() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("jargon.txt")
        try Self.write("one", to: file, modified: Self.modified)
        let runs = AuditCRuns()
        let follower = FileFollower<String>(every: 0.5) { url in
            runs.ran()
            return auditCText(url)
        }
        _ = follower.value(file)
        #expect(await AuditCWait.eventually { follower.value(file) == "one" }, "never read")
        try Self.write("two", to: file, modified: Self.modified.addingTimeInterval(60))
        let now = follower.value(file)
        #expect(now == "one", "not the value as last read, at once")
        #expect(await AuditCWait.eventually { follower.value(file) == "two" }, "the changed file never read again")
        let until = Date().addingTimeInterval(1.2)
        while Date() < until {
            _ = follower.value(file)
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(runs.count == 2, "\(runs.count) reads of a file that changed once")
        #expect(runs.onMainThread == 0, "read on the main thread")
    }

    @Test func anotherFileIsReadAtOnce() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (first, second) = (folder.appendingPathComponent("a.txt"), folder.appendingPathComponent("b.txt"))
        try Self.write("A", to: first, modified: Self.modified)
        try Self.write("B", to: second, modified: Self.modified)
        let runs = AuditCRuns()
        let follower = FileFollower<String>(every: 60) { url in
            runs.ran()
            return auditCText(url)
        }
        _ = follower.value(first)
        #expect(await AuditCWait.eventually { follower.value(first) == "A" }, "never read")
        let other = follower.value(second)
        #expect(other == nil, "another file's value: \(String(describing: other))")
        #expect(await AuditCWait.eventually { follower.value(second) == "B" }, "another file not read at once")
        #expect(runs.onMainThread == 0, "read on the main thread")
    }

    @Test func aReadMadeElsewhereIsKeptUnlessTheFileChangedSince() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("jargon.txt")
        try Self.write("one", to: file, modified: Self.modified)
        let runs = AuditCRuns()
        let follower = FileFollower<String>(every: 60) { url in
            runs.ran()
            return auditCText(url)
        }
        follower.take(file, date: Self.modified, value: "read at launch")
        #expect(await AuditCWait.eventually { follower.value(file) == "read at launch" }, "the read made elsewhere not kept")
        await AuditCWait.settle()
        _ = follower.value(file)
        await AuditCWait.settle()
        #expect(runs.count == 0, "read again though unchanged since")

        let changed = folder.appendingPathComponent("changed.txt")
        try Self.write("fresh", to: changed, modified: Self.modified.addingTimeInterval(60))
        follower.take(changed, date: Self.modified, value: "stale")
        var seen: [String?] = []
        let fresh = await AuditCWait.eventually {
            let value = follower.value(changed)
            seen.append(value)
            return value == "fresh"
        }
        #expect(fresh, "the file changed since never read: \(seen)")
        #expect(!seen.contains("stale"), "a read of a file that changed since was kept")
    }

    @Test func aMissingFileReadsAsItsEmptyValue() async throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let missing = folder.appendingPathComponent("none.txt")
        let follower = FileFollower<String>(every: 0.2) { url in auditCText(url) }
        let first = follower.value(missing)
        #expect(first == nil)
        #expect(await AuditCWait.eventually { follower.value(missing) == "" }, "a missing file never read as empty")
        try Self.write("made", to: missing, modified: Date())
        #expect(await AuditCWait.eventually { follower.value(missing) == "made" }, "the file made since never read")
    }

    @Test func theJargonListFollowsItsFileOffTheMainThread() throws {
        let live = try AuditCSource.code("Sources/AllInOneIME/LiveSettings.swift")
        let jargon = try AuditCSource.block(live, "enum LiveJargon")
        #expect(jargon.contains("FileFollower"), "LiveJargon doesn't follow its file with FileFollower:\n\(jargon)")
        let entries = try AuditCSource.block(jargon, "func entries(for")
        for call in ["FileDate.own", "JargonLibrary.load", "modificationDate("] {
            #expect(!entries.contains(call), "entries(for:) calls \(call) on the main thread:\n\(entries)")
        }
    }
}

private func auditCText(_ url: URL) -> String {
    (try? String(contentsOf: url, encoding: .utf8)) ?? ""
}
